import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../core/api.dart';

// =====================================================================================================
// CBT exams without internet. The server side is api/v1/lib/cbt_offline.php (pack, sync, flags).
// 1) an admin downloads an exam pack: the questions and class list are in a block locked with the exam code
// 2) the invigilator types the code once on the device; students then sit the exam with no network
// 3) finished exams wait in an outbox on the phone and are sent when the phone is online again
// =====================================================================================================

// ---------- unlocking the pack (same steps as the server: PBKDF2-HMAC-SHA256, HMAC-SHA256 stream, HMAC tag) ----------

Uint8List _pbkdf2(Uint8List password, Uint8List salt, int iterations, int length) {
  final mac = Hmac(sha256, password);
  final out = BytesBuilder();
  var block = 1;
  while (out.length < length) {
    final first = Uint8List(salt.length + 4)..setAll(0, salt);
    first[salt.length] = (block >> 24) & 255;
    first[salt.length + 1] = (block >> 16) & 255;
    first[salt.length + 2] = (block >> 8) & 255;
    first[salt.length + 3] = block & 255;
    var u = Uint8List.fromList(mac.convert(first).bytes);
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = Uint8List.fromList(mac.convert(u).bytes);
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    out.add(t);
    block++;
  }
  return Uint8List.fromList(out.toBytes().sublist(0, length));
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var r = 0;
  for (var i = 0; i < a.length; i++) {
    r |= a[i] ^ b[i];
  }
  return r == 0;
}

/// Runs inside an isolate. Input: [json of the block, exam code]. Output: the decrypted JSON text, or null for a wrong code.
String? _decryptJob(List<String> args) {
  try {
    final blk = jsonDecode(args[0]) as Map;
    final salt = base64.decode('${blk['salt']}');
    final nonce = base64.decode('${blk['nonce']}');
    final ct = base64.decode('${blk['data']}');
    final tag = base64.decode('${blk['tag']}');
    final keys = _pbkdf2(Uint8List.fromList(utf8.encode(args[1])), Uint8List.fromList(salt), (blk['iter'] as num).toInt(), 64);
    final ek = keys.sublist(0, 32);
    final mk = keys.sublist(32, 64);
    final signed = BytesBuilder()
      ..add(utf8.encode('RCBT1'))
      ..add(salt)
      ..add(nonce)
      ..add(ct);
    if (!_sameBytes(Hmac(sha256, mk).convert(signed.toBytes()).bytes, tag)) return null; // wrong code
    final stream = Hmac(sha256, ek);
    final plain = Uint8List(ct.length);
    var pos = 0;
    var counter = 0;
    while (pos < ct.length) {
      final msg = BytesBuilder()
        ..add(nonce)
        ..add([(counter >> 24) & 255, (counter >> 16) & 255, (counter >> 8) & 255, counter & 255]);
      final ks = stream.convert(msg.toBytes()).bytes;
      for (var i = 0; i < ks.length && pos < ct.length; i++, pos++) {
        plain[pos] = ct[pos] ^ ks[i];
      }
      counter++;
    }
    return utf8.decode(gzip.decode(plain));
  } catch (_) {
    return null;
  }
}

/// The unlocked pack contents {students, questions, answers}, or null when the code is wrong.
Future<Map<String, dynamic>?> cbtUnlockPack(Map<String, dynamic> secureBlock, String code) async {
  final txt = await compute(_decryptJob, [jsonEncode(secureBlock), code]);
  if (txt == null) return null;
  return Map<String, dynamic>.from(jsonDecode(txt) as Map);
}

// ---------- files on the phone ----------

String _sk(String base) => sha1.convert(utf8.encode(base)).toString().substring(0, 8);

class CbtOfflineStore {
  CbtOfflineStore._();
  static final CbtOfflineStore instance = CbtOfflineStore._();

  Directory? _d;
  Future<Directory> _dir() async {
    if (_d != null) return _d!;
    final root = await getApplicationDocumentsDirectory();
    final d = Directory('${root.path}/cbt_offline');
    if (!await d.exists()) await d.create(recursive: true);
    return _d = d;
  }

  Future<File> _f(String name) async => File('${(await _dir()).path}/$name');

  Future<Map<String, dynamic>?> _read(File f) async {
    try {
      if (!await f.exists()) return null;
      return Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(File f, Object data) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(f.path);
  }

  Future<List<File>> _list(String prefix) async {
    final out = <File>[];
    try {
      await for (final e in (await _dir()).list()) {
        if (e is File && e.uri.pathSegments.last.startsWith(prefix) && e.path.endsWith('.json')) out.add(e);
      }
    } catch (_) {}
    return out;
  }

  // packs
  Future<void> savePack(String base, Map<String, dynamic> pack) async {
    pack['saved_epoch'] = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await _write(await _f('pack_${_sk(base)}_${(pack['exam'] as Map)['exam_id']}.json'), pack);
  }

  Future<Map<String, dynamic>?> loadPack(String base, int examId) async => _read(await _f('pack_${_sk(base)}_$examId.json'));

  Future<List<Map<String, dynamic>>> listPacks(String base) async {
    final out = <Map<String, dynamic>>[];
    for (final f in await _list('pack_${_sk(base)}_')) {
      final p = await _read(f);
      if (p != null) out.add(p);
    }
    out.sort((a, b) => '${(a['exam'] as Map)['title']}'.compareTo('${(b['exam'] as Map)['title']}'));
    return out;
  }

  Future<void> deletePack(String base, int examId) async {
    final f = await _f('pack_${_sk(base)}_$examId.json');
    if (await f.exists()) await f.delete();
  }

  // an exam in progress (so it survives the app being closed)
  Future<void> saveRun(String base, int examId, int studentId, Map<String, dynamic> run) async => _write(await _f('run_${_sk(base)}_${examId}_$studentId.json'), run);
  Future<Map<String, dynamic>?> loadRun(String base, int examId, int studentId) async => _read(await _f('run_${_sk(base)}_${examId}_$studentId.json'));
  Future<void> deleteRun(String base, int examId, int studentId) async {
    final f = await _f('run_${_sk(base)}_${examId}_$studentId.json');
    if (await f.exists()) await f.delete();
  }

  // finished exams waiting to be sent
  Future<void> saveOutbox(String base, Map<String, dynamic> item) async {
    final a = item['attempt'] as Map;
    await _write(await _f('out_${_sk(base)}_${item['exam_id']}_${a['student_id']}_${a['started_epoch']}.json'), item);
  }

  Future<bool> hasOutbox(String base, int examId, int studentId) async => (await _list('out_${_sk(base)}_${examId}_${studentId}_')).isNotEmpty;

  Future<List<MapEntry<File, Map<String, dynamic>>>> listOutbox(String base, {int? examId}) async {
    final out = <MapEntry<File, Map<String, dynamic>>>[];
    for (final f in await _list(examId == null ? 'out_${_sk(base)}_' : 'out_${_sk(base)}_${examId}_')) {
      final m = await _read(f);
      if (m != null) out.add(MapEntry(f, m));
    }
    return out;
  }

  /// The admin types the current exam code again (it was changed after the pack was made): updates every waiting item of that exam.
  Future<void> updateOutboxCode(String base, int examId, String code) async {
    for (final e in await listOutbox(base, examId: examId)) {
      e.value['code'] = code;
      await _write(e.key, e.value);
    }
  }

  // what the server said about sent items that were not simply accepted (duplicates, rejected)
  Future<List<Map<String, dynamic>>> report(String base) async {
    final m = await _read(await _f('report_${_sk(base)}.json'));
    return m == null ? [] : [for (final e in (m['items'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
  }

  Future<void> addReport(String base, List<Map<String, dynamic>> items) async {
    if (items.isEmpty) return;
    final all = [...await report(base), ...items];
    await _write(await _f('report_${_sk(base)}.json'), {'items': all.length > 200 ? all.sublist(all.length - 200) : all});
  }

  Future<void> clearReport(String base) async {
    final f = await _f('report_${_sk(base)}.json');
    if (await f.exists()) await f.delete();
  }
}

// ---------- the paper one student sits ----------

/// Everything the exam screen needs to run one student's exam from the pack, plus saving progress and finishing.
class CbtOfflineRun {
  final String base;
  final String deviceId;
  final String deviceLabel;
  final String code;
  final Map<String, dynamic> exam; // pack meta
  final String packVersion;
  final Map<String, dynamic> student; // id, reg, name
  final Map<int, String>? correct; // real letters; only when the admin allowed students to see results
  final int startedEpoch;
  final Map<int, Map<String, String>> perm = {}; // question id -> shown letter -> real letter
  int elapsedAtResume; // seconds already used when this run was (re)opened
  final int resumedAtEpoch;
  Map<int, String> savedAnswers = {};
  Map<int, int> at = {}; // question id -> seconds since start when answered
  int savedWarnings = 0;

  CbtOfflineRun({
    required this.base,
    required this.deviceId,
    required this.deviceLabel,
    required this.code,
    required this.exam,
    required this.packVersion,
    required this.student,
    required this.correct,
    required this.startedEpoch,
    required this.elapsedAtResume,
    required this.resumedAtEpoch,
  });

  int get examId => (exam['exam_id'] as num).toInt();
  int get studentId => (student['id'] as num).toInt();
  int get durationSeconds => (exam['duration'] as num).toInt() * 60;

  /// Builds the paper in the shape CbtExamScreen reads. The order and option shuffle are fixed for this student and exam (same after a restart).
  Map<String, dynamic> buildPaper(Map<String, dynamic> secure) {
    final subjects = [for (final s in (exam['subjects'] as List)) Map<String, dynamic>.from(s as Map)];
    final questions = [for (final q in (secure['questions'] as List)) Map<String, dynamic>.from(q as Map)];
    final digest = sha256.convert(utf8.encode('$examId|$studentId')).bytes;
    final seed = (digest[0] << 24) | (digest[1] << 16) | (digest[2] << 8) | digest[3];
    final shuffleQ = exam['shuffle_q'] == true;
    final shuffleO = exam['shuffle_o'] == true;
    final out = <Map<String, dynamic>>[];
    for (final s in subjects) {
      final sid = (s['id'] as num).toInt();
      final list = questions.where((q) => (q['subject_id'] as num).toInt() == sid).toList();
      if (shuffleQ) list.shuffle(Random(seed ^ sid));
      for (final q in list) {
        final qid = (q['id'] as num).toInt();
        final opts = Map<String, dynamic>.from(q['options'] as Map);
        final letters = ['A', 'B', 'C', 'D'].where((k) => '${opts[k]}'.trim().isNotEmpty).toList();
        final order = List<String>.from(letters);
        if (shuffleO && !(letters.length == 2 && '${opts['A']}'.trim().toLowerCase() == 'true' && '${opts['B']}'.trim().toLowerCase() == 'false')) order.shuffle(Random(seed ^ qid ^ 0x5bd1));
        final shown = <String, String>{for (final k in ['A', 'B', 'C', 'D']) k: ''};
        final map = <String, String>{};
        for (var i = 0; i < letters.length; i++) {
          shown[letters[i]] = '${opts[order[i]]}';
          map[letters[i]] = order[i]; // shown letter -> real letter
        }
        perm[qid] = map;
        out.add({'id': qid, 'subject_id': sid, 'subject': q['subject'], 'q': q['q'], 'options': shown});
      }
    }
    final left = (durationSeconds - elapsedNow).clamp(0, 1 << 30).toInt();
    final minMin = (exam['min_minutes'] as num?)?.toInt() ?? 0;
    final wait = minMin > 0 ? ((minMin < (exam['duration'] as num).toInt() ? minMin : (exam['duration'] as num).toInt()) * 60 - elapsedNow).clamp(0, 1 << 30).toInt() : 0;
    return {
      'token': 'offline',
      'attempt_id': null,
      'title': exam['title'],
      'calculator': exam['calculator'] != false,
      'subjects': [for (final s in subjects) {'id': s['id'], 'name': s['name']}],
      'questions': out,
      'answers': {for (final e in savedAnswers.entries) '${e.key}': e.value},
      'remaining_seconds': left,
      'warnings': savedWarnings,
      'max_warnings': (exam['max_warnings'] as num?)?.toInt() ?? 3,
      'submit_wait': wait,
      'min_answered': (exam['min_answered'] as num?)?.toInt() ?? 0,
      'lock_mode': exam['lock_mode'] ?? 'off',
    };
  }

  /// Seconds used so far. A restart adds the time the app was closed (the exam clock keeps running, as online).
  int get elapsedNow {
    final nowE = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return elapsedAtResume + (nowE - resumedAtEpoch).clamp(0, 1 << 30).toInt();
  }

  Map<String, dynamic> _runJson(Map<int, String> shown, int warnings, int elapsed) => {
        'started_epoch': startedEpoch,
        'elapsed': elapsed,
        'saved_epoch': DateTime.now().millisecondsSinceEpoch ~/ 1000,
        'warnings': warnings,
        'pack_version': packVersion,
        'answers': {for (final e in shown.entries) '${e.key}': e.value},
        'at': {for (final e in at.entries) '${e.key}': e.value},
      };

  Future<void> saveProgress(Map<int, String> shown, int warnings, int elapsed) async {
    for (final k in shown.keys) {
      at.putIfAbsent(k, () => elapsed);
    }
    try {
      await CbtOfflineStore.instance.saveRun(base, examId, studentId, _runJson(shown, warnings, elapsed));
    } catch (_) {}
  }

  void notePick(int qid, int elapsed) => at[qid] = elapsed;

  /// The score shown on the phone, only when the admin allowed results to be shown (otherwise the answers are not on the phone at all).
  Map<String, dynamic>? localResult(Map<int, String> shown, List<Map<String, dynamic>> questions) {
    final c = correct;
    if (c == null) return null;
    final per = <int, Map<String, dynamic>>{};
    var ok = 0;
    var total = 0;
    for (final q in questions) {
      final qid = (q['id'] as num).toInt();
      final sid = (q['subject_id'] as num).toInt();
      final row = per.putIfAbsent(sid, () => {'subject': '${q['subject']}', 'correct': 0, 'total': 0});
      row['total'] = (row['total'] as int) + 1;
      total++;
      final real = perm[qid]?[shown[qid] ?? ''];
      if (real != null && real == c[qid]) {
        row['correct'] = (row['correct'] as int) + 1;
        ok++;
      }
    }
    return {'correct': ok, 'total': total, 'subjects': per.values.toList(), 'local': true};
  }

  /// Puts the finished exam in the outbox and clears the in-progress copy. After this the phone only has to send it.
  Future<void> finish(Map<int, String> shown, int warnings, int elapsed, String endedBy) async {
    final real = <String, String>{};
    for (final e in shown.entries) {
      final r = perm[e.key]?[e.value];
      if (r != null) real['${e.key}'] = r;
    }
    final store = CbtOfflineStore.instance;
    await store.saveOutbox(base, {
      'exam_id': examId,
      'code': code,
      'device_id': deviceId,
      'device_label': deviceLabel,
      'pack_version': packVersion,
      'title': exam['title'],
      'student_name': student['name'],
      'saved_epoch': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'attempt': {
        'student_id': studentId,
        'reg_number': student['reg'],
        'started_epoch': startedEpoch,
        'elapsed_seconds': elapsed,
        'ended_by': endedBy,
        'warnings': warnings,
        'answers': real,
        'at': {for (final e in at.entries) if (real.containsKey('${e.key}')) '${e.key}': e.value},
      },
    });
    await store.deleteRun(base, examId, studentId);
  }
}

// ---------- sending finished exams ----------

class CbtSyncSummary {
  final int sent; // accepted by the server
  final int flagged; // duplicates or rejected
  final int waiting; // still on the phone
  final String? error; // why the rest is waiting, when it is not just "no internet"
  const CbtSyncSummary(this.sent, this.flagged, this.waiting, this.error);
}

bool _cbtSyncing = false;

/// Sends every finished exam waiting on this phone. Safe to call any time: with no internet nothing is lost, it just waits.
Future<CbtSyncSummary> cbtOfflineSync(ApiClient api, String base) async {
  final store = CbtOfflineStore.instance;
  if (_cbtSyncing) return CbtSyncSummary(0, 0, (await store.listOutbox(base)).length, null);
  _cbtSyncing = true;
  var sent = 0;
  var flagged = 0;
  String? error;
  try {
    final items = await store.listOutbox(base);
    final byExam = <int, List<MapEntry<File, Map<String, dynamic>>>>{};
    for (final e in items) {
      byExam.putIfAbsent((e.value['exam_id'] as num).toInt(), () => []).add(e);
    }
    for (final entry in byExam.entries) {
      final list = entry.value;
      for (var i = 0; i < list.length; i += 25) {
        final chunk = list.sublist(i, min(i + 25, list.length));
        final first = chunk.first.value;
        try {
          final d = Map<String, dynamic>.from(await api.request('POST', base, 'cbtx/offline/sync', body: {
            'exam_id': entry.key,
            'code': first['code'],
            'device_id': first['device_id'],
            'device_label': first['device_label'],
            'pack_version': first['pack_version'],
            'attempts': [for (final c in chunk) c.value['attempt']],
          }) as Map);
          final results = (d['results'] as List? ?? const []);
          final report = <Map<String, dynamic>>[];
          for (final c in chunk) {
            final a = c.value['attempt'] as Map;
            Map? r;
            for (final x in results) {
              if (x is Map && x['student_id'] == a['student_id'] && x['started_epoch'] == a['started_epoch']) r = x;
            }
            if (r == null || r['status'] == 'retry') continue;
            final st = '${r['status']}';
            if (st == 'accepted') {
              sent++;
            } else {
              flagged++;
              report.add({
                'title': c.value['title'], 'student': c.value['student_name'], 'reg': a['reg_number'], 'status': st,
                'flags': r['flags'] ?? const [], 'message': r['message'] ?? '', 'at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
              });
            }
            try {
              await c.key.delete();
            } catch (_) {}
          }
          await store.addReport(base, report);
        } on ApiException catch (e) {
          if (e.isNetwork) {
            error = null;
            break; // no internet: try again later
          }
          error = e.code == 'invalid_entry' ? 'The exam code was changed after this pack was made. Open the exam under CBT Exams > Offline and enter the current code.' : e.message;
        }
      }
    }
  } catch (_) {
    // reading the outbox failed: nothing was removed
  } finally {
    _cbtSyncing = false;
  }
  return CbtSyncSummary(sent, flagged, (await store.listOutbox(base)).length, error);
}
