import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'api.dart';
import 'offline.dart';
import 'state.dart';

class PackHit {
  final DateTime time;
  final dynamic data;
  const PackHit(this.time, this.data);
}

/// What is saved on the phone, for the Offline lessons card.
class PackSummary {
  final DateTime? savedAt;
  final int subjects;
  final int notes;
  final int mediaFiles;
  final int mediaBytes;
  final String term;
  final bool complete;
  const PackSummary({this.savedAt, this.subjects = 0, this.notes = 0, this.mediaFiles = 0, this.mediaBytes = 0, this.term = '', this.complete = true});
  bool get isEmpty => savedAt == null;
}

/// Lessons kept on the phone for use without internet. One file per school and signed-in user, separate from the
/// small quick cache, so a full download never pushes other saved screens out. Videos and audio are saved as files.
class LessonPack {
  static final Map<String, Map<String, dynamic>> _mem = {};
  static final Map<String, Timer> _timers = {};

  static String safe(String scope) => scope.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  /// Same shape as the quick cache key (path and sorted query), so every lesson screen can look a page up.
  static String key(String path, Map<String, dynamic>? q) {
    final keys = (q ?? const <String, dynamic>{}).keys.toList()..sort();
    return '$path?${keys.map((k) => '$k=${q![k]}').join('&')}';
  }

  static Future<Directory> _root() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/lesson_pack');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static Future<File> _file(String scope) async => File('${(await _root()).path}/${safe(scope)}.json');

  static Future<Directory> _mediaDir(String scope) async => Directory('${(await _root()).path}/${safe(scope)}_media');

  static Future<Map<String, dynamic>> _data(String scope) async {
    final hit = _mem[scope];
    if (hit != null) return hit;
    var m = <String, dynamic>{'items': <String, dynamic>{}, 'meta': <String, dynamic>{}};
    try {
      final f = await _file(scope);
      if (f.existsSync()) {
        final j = jsonDecode(await f.readAsString());
        if (j is Map) {
          m = {
            'items': Map<String, dynamic>.from((j['items'] as Map?) ?? const {}),
            'meta': Map<String, dynamic>.from((j['meta'] as Map?) ?? const {}),
          };
        }
      }
    } catch (_) {}
    _mem[scope] = m;
    return m;
  }

  static Future<PackHit?> get(String scope, String k) async {
    final e = (await _data(scope))['items'][k];
    if (e is! Map) return null;
    return PackHit(DateTime.fromMillisecondsSinceEpoch((e['t'] as num?)?.toInt() ?? 0), e['d']);
  }

  static Future<void> put(String scope, String k, dynamic d) async {
    (await _data(scope))['items'][k] = {'t': DateTime.now().millisecondsSinceEpoch, 'd': d};
  }

  /// A page that is already saved is kept up to date whenever it is read online.
  static Future<void> refresh(String scope, String k, dynamic d) async {
    final m = await _data(scope);
    if (!(m['items'] as Map).containsKey(k)) return;
    await put(scope, k, d);
    _timers[scope]?.cancel();
    _timers[scope] = Timer(const Duration(seconds: 4), () => save(scope));
  }

  static Future<void> setMeta(String scope, Map<String, dynamic> meta) async {
    (await _data(scope))['meta'] = meta;
  }

  static Future<void> save(String scope) async {
    try {
      final f = await _file(scope);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(await _data(scope)), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  static Future<PackSummary> summary(String scope) async {
    final data = await _data(scope);
    final meta = Map<String, dynamic>.from((data['meta'] as Map?) ?? const {});
    final t = (meta['saved_at'] as num?)?.toInt();
    if (t == null) return const PackSummary();
    // Counted from what is really saved, so several smaller downloads add up.
    var subjects = 0, notes = 0;
    (data['items'] as Map).forEach((k, v) {
      final d = v is Map ? v['d'] : null;
      if (d is! Map) return;
      final key = '$k';
      if (key.startsWith('lessons/weeks?')) {
        if (((d['weeks'] as List?) ?? const []).isNotEmpty) subjects++;
      } else if (key.startsWith('lessons/topics?')) {
        for (final x in ((d['topics'] as List?) ?? const [])) {
          if (x is Map && (x['text'] ?? '').toString().isNotEmpty) notes++;
        }
      }
    });
    var files = 0, bytes = 0;
    try {
      final dir = await _mediaDir(scope);
      if (dir.existsSync()) {
        for (final e in dir.listSync()) {
          if (e is File && !e.path.endsWith('.part')) {
            files++;
            bytes += e.lengthSync();
          }
        }
      }
    } catch (_) {}
    return PackSummary(
      savedAt: DateTime.fromMillisecondsSinceEpoch(t),
      subjects: subjects,
      notes: notes,
      mediaFiles: files,
      mediaBytes: bytes,
      term: '${meta['term'] ?? ''}',
      complete: meta['complete'] != false,
    );
  }

  static Future<void> clear(String scope) async {
    _timers[scope]?.cancel();
    _mem.remove(scope);
    try {
      final f = await _file(scope);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
    try {
      final d = await _mediaDir(scope);
      if (d.existsSync()) d.deleteSync(recursive: true);
    } catch (_) {}
  }

  /// The saved copy of a video or audio file, or null when it is not on the phone.
  static Future<String?> mediaFile(String scope, int id) async {
    try {
      final d = await _mediaDir(scope);
      if (!d.existsSync()) return null;
      for (final e in d.listSync()) {
        final name = e.path.split('/').last;
        if (name.startsWith('$id.') && !name.endsWith('.part')) return e.path;
      }
    } catch (_) {}
    return null;
  }

  /// Saves one file. Returns its size. A file that is already saved is not downloaded again.
  static Future<int> downloadMedia(String scope, int id, String url, {bool audio = false, CancelToken? token}) async {
    final have = await mediaFile(scope, id);
    if (have != null) return File(have).lengthSync();
    final dir = await _mediaDir(scope);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final segs = Uri.parse(url).pathSegments;
    final last = segs.isEmpty ? '' : segs.last;
    var ext = last.contains('.') ? last.split('.').last.toLowerCase() : '';
    if (!const {'mp4', 'webm', 'mp3', 'm4a', 'ogg'}.contains(ext)) ext = audio ? 'mp3' : 'mp4';
    final dest = '${dir.path}/$id.$ext';
    final part = '$dest.part';
    try {
      await Dio().download(url, part, cancelToken: token);
      await File(part).rename(dest);
    } catch (_) {
      try {
        final p = File(part);
        if (p.existsSync()) p.deleteSync();
      } catch (_) {}
      rethrow;
    }
    return File(dest).lengthSync();
  }
}

final lessonPackSummaryProvider = FutureProvider.autoDispose<PackSummary>((ref) async {
  ref.watch(lessonDownloadProvider.select((s) => s.version));
  return LessonPack.summary(OfflineStore.scopeOf(ref.read(appProvider)));
});

class SubjectProgress {
  final String label;
  final int total;
  final int done;
  final String status; // waiting | working | done
  const SubjectProgress(this.label, {this.total = 0, this.done = 0, this.status = 'waiting'});
  SubjectProgress copy({int? total, int? done, String? status}) =>
      SubjectProgress(label, total: total ?? this.total, done: done ?? this.done, status: status ?? this.status);
}

class DownloadState {
  final bool running;
  final bool media;
  final String stage;
  final List<SubjectProgress> subjects;
  final int total;
  final int done;
  final int mediaTotal;
  final int mediaDone;
  final String? error;
  final String? result;
  final int version;
  const DownloadState({
    this.running = false,
    this.media = true,
    this.stage = '',
    this.subjects = const [],
    this.total = 0,
    this.done = 0,
    this.mediaTotal = 0,
    this.mediaDone = 0,
    this.error,
    this.result,
    this.version = 0,
  });

  DownloadState copy({
    bool? running,
    String? stage,
    List<SubjectProgress>? subjects,
    int? total,
    int? done,
    int? mediaTotal,
    int? mediaDone,
    String? error,
    String? result,
    int? version,
  }) =>
      DownloadState(
        running: running ?? this.running,
        media: media,
        stage: stage ?? this.stage,
        subjects: subjects ?? this.subjects,
        total: total ?? this.total,
        done: done ?? this.done,
        mediaTotal: mediaTotal ?? this.mediaTotal,
        mediaDone: mediaDone ?? this.mediaDone,
        error: error ?? this.error,
        result: result ?? this.result,
        version: version ?? this.version,
      );
}

/// One class and subject the teacher chose to save. [weeks] holds week numbers; null means every week.
class DownloadPick {
  final int classId;
  final String className;
  final int subjectId;
  final String subjectName;
  final Set<int>? weeks;
  const DownloadPick(this.classId, this.className, this.subjectId, this.subjectName, {this.weeks});
}

class _Stopped implements Exception {}

final lessonDownloadProvider = NotifierProvider<LessonDownloader, DownloadState>(LessonDownloader.new);

/// Downloads the lessons the teacher chose (term, classes, subjects, weeks): topics, notes and the list of videos and
/// audio, and (when asked) the video and audio files themselves. It keeps running when the screen is closed, as long
/// as the app stays open. Nothing is downloaded until the teacher picks what to save.
class LessonDownloader extends Notifier<DownloadState> {
  bool _stop = false;
  CancelToken? _token;

  @override
  DownloadState build() => const DownloadState();

  void stop() {
    _stop = true;
    _token?.cancel();
  }

  void _check() {
    if (_stop) throw _Stopped();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  void _row(int i, {int? total, int? done, String? status}) {
    final l = [...state.subjects];
    l[i] = l[i].copy(total: total, done: done, status: status);
    state = state.copy(subjects: l);
  }

  Future<List<Map<String, dynamic>>> _mediaList(AppController ctrl, String scope, int topicId) async {
    final q = {'topic_id': topicId};
    try {
      final d = Map<String, dynamic>.from(await ctrl.authed('GET', 'lessons/media', query: q) as Map);
      await LessonPack.put(scope, LessonPack.key('lessons/media', q), d);
      return _maps(d['media']);
    } on ApiException catch (e) {
      if (e.isNetwork || e.isUnauthenticated) rethrow;
      return [];
    }
  }

  Future<void> start({required bool media, required int termId, required String termName, required List<DownloadPick> picks}) async {
    if (state.running || picks.isEmpty) return;
    _stop = false;
    final ctrl = ref.read(appProvider.notifier);
    final scope = OfflineStore.scopeOf(ref.read(appProvider));
    state = DownloadState(running: true, media: media, stage: 'Getting your weeks...', version: state.version);

    var pairsCount = 0, topicsSeen = 0, mediaFiles = 0, mediaBytes = 0, mediaTotal = 0, mediaDone = 0;
    var complete = false;
    try {
      final pairs = picks;
      pairsCount = pairs.length;
      state = state.copy(
        stage: 'Finding your weeks...',
        subjects: [for (final p in pairs) SubjectProgress('${p.className}  |  ${p.subjectName}')],
      );

      final weeksOf = <List<Map<String, dynamic>>>[];
      var total = 0;
      for (var i = 0; i < pairs.length; i++) {
        _check();
        final p = pairs[i];
        final q = {'class_id': p.classId, 'subject_id': p.subjectId, 'term_id': termId};
        final wd = Map<String, dynamic>.from(await ctrl.authed('GET', 'lessons/weeks', query: q) as Map);
        await LessonPack.put(scope, LessonPack.key('lessons/weeks', q), wd);
        final w = _maps(wd['weeks']).where((e) => p.weeks == null || p.weeks!.contains((e['week_number'] as num?)?.toInt())).toList();
        weeksOf.add(w);
        final n = w.fold<int>(0, (a, e) => a + ((e['topic_count'] as num?)?.toInt() ?? 0));
        total += n;
        _row(i, total: n, status: n == 0 ? 'done' : 'waiting');
      }
      state = state.copy(total: total);

      for (var i = 0; i < pairs.length; i++) {
        if (weeksOf[i].isEmpty) continue;
        final p = pairs[i];
        _row(i, status: 'working');
        state = state.copy(stage: 'Saving ${p.className}, ${p.subjectName}...');
        var done = 0;
        for (final w in weeksOf[i]) {
          _check();
          final q = {'week_id': (w['id'] as num).toInt()};
          final td = Map<String, dynamic>.from(await ctrl.authed('GET', 'lessons/topics', query: q) as Map);
          await LessonPack.put(scope, LessonPack.key('lessons/topics', q), td);
          final topics = _maps(td['topics']);
          for (var k = 0; k < topics.length; k += 4) {
            _check();
            final chunk = topics.skip(k).take(4).toList();
            final lists = await Future.wait(chunk.map((t) => _mediaList(ctrl, scope, (t['topic_id'] as num).toInt())));
            for (var j = 0; j < chunk.length; j++) {
              topicsSeen++;
              if (media) {
                for (final m in lists[j]) {
                  if ('${m['type']}' == 'youtube') continue;
                  _check();
                  mediaTotal++;
                  state = state.copy(mediaTotal: mediaTotal, stage: 'Saving ${m['title']}...');
                  try {
                    _token = CancelToken();
                    mediaBytes += await LessonPack.downloadMedia(scope, (m['id'] as num).toInt(), '${m['url']}',
                        audio: '${m['type']}' == 'audio', token: _token);
                    mediaFiles++;
                  } on DioException catch (e) {
                    if (CancelToken.isCancel(e)) throw _Stopped();
                    // This one file could not be saved. The rest carry on.
                  } catch (_) {}
                  mediaDone++;
                  state = state.copy(mediaDone: mediaDone);
                }
              }
              done++;
              _row(i, done: done);
              state = state.copy(done: state.done + 1);
            }
          }
        }
        _row(i, status: 'done');
        await LessonPack.save(scope);
      }
      complete = true;
      state = state.copy(
        running: false,
        stage: 'Done',
        result: 'Saved $pairsCount ${pairsCount == 1 ? 'subject' : 'subjects'}'
            '${mediaFiles > 0 ? ' and $mediaFiles video and audio files' : ''}. You can now open them without internet.',
      );
    } on _Stopped {
      state = state.copy(running: false, stage: 'Stopped', result: 'Stopped. Everything saved so far is kept.');
    } on ApiException catch (e) {
      state = state.copy(
        running: false,
        stage: 'Stopped',
        error: e.isNetwork
            ? 'The connection was lost. What was saved so far is kept. Connect and tap Download again to continue.'
            : e.message,
      );
    } catch (_) {
      state = state.copy(running: false, stage: 'Stopped', error: 'Something went wrong. What was saved so far is kept. Please try again.');
    }
    if (pairsCount > 0) {
      final prev = await LessonPack.summary(scope);
      final names = <String>{...prev.term.split(', ').where((x) => x.isNotEmpty), if (termName.isNotEmpty) termName};
      await LessonPack.setMeta(scope, {
        'saved_at': DateTime.now().millisecondsSinceEpoch,
        'term': names.join(', '),
        'complete': complete,
      });
    }
    await LessonPack.save(scope);
    state = state.copy(version: state.version + 1);
  }
}
