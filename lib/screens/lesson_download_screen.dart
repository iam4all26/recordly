import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/lesson_pack.dart';
import '../core/offline.dart';
import '../core/state.dart';
import 'settings_widgets.dart';
import 'widgets.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String lessonPackWhen(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.day} ${_months[t.month - 1]} ${t.year}, ${two(t.hour)}:${two(t.minute)}';
}

String _size(int b) {
  if (b <= 0) return '0 KB';
  if (b >= 1073741824) return '${(b / 1073741824).toStringAsFixed(1)} GB';
  if (b >= 1048576) return '${(b / 1048576).toStringAsFixed(1)} MB';
  return '${math.max(1, (b / 1024).round())} KB';
}

Widget _ldHeader(BuildContext context) {
  return CurvedHeader(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
    curve: 24,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          Material(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.of(context).maybePop(),
              child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Offline lessons', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text('Save your lessons on this phone', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(Icons.download_for_offline, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

/// The teacher chooses what to save (term, classes, subjects, weeks) and nothing is downloaded until Download is tapped.
class LessonDownloadScreen extends ConsumerStatefulWidget {
  const LessonDownloadScreen({super.key});

  @override
  ConsumerState<LessonDownloadScreen> createState() => _LessonDownloadScreenState();
}

class _LessonDownloadScreenState extends ConsumerState<LessonDownloadScreen> {
  bool _media = true;
  bool _loading = true;
  String? _loadError;
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _terms = [];
  int? _termId;
  final Map<int, List<Map<String, dynamic>>> _subjects = {};
  final Set<String> _picked = {}; // 'classId:subjectId'
  bool _allWeeks = true;
  bool _loadingWeeks = false;
  List<int> _weekNumbers = [];
  final Set<int> _weeks = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final ctrl = ref.read(appProvider.notifier);
    final scope = OfflineStore.scopeOf(ref.read(appProvider));
    try {
      final cls = Map<String, dynamic>.from(await ctrl.authed('GET', 'lessons/classes') as Map);
      await LessonPack.put(scope, LessonPack.key('lessons/classes', null), cls);
      _classes = _maps(cls['classes']);
      _terms = _maps(cls['terms']);
      _termId = (cls['current_term_id'] as num?)?.toInt() ?? (_terms.isEmpty ? null : (_terms.first['id'] as num).toInt());
      for (final c in _classes) {
        final cid = (c['id'] as num).toInt();
        final q = {'class_id': cid};
        final sd = Map<String, dynamic>.from(await ctrl.authed('GET', 'lessons/subjects', query: q) as Map);
        await LessonPack.put(scope, LessonPack.key('lessons/subjects', q), sd);
        _subjects[cid] = _maps(sd['subjects']);
      }
      await LessonPack.save(scope);
      if (mounted) setState(() => _loading = false);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = e.isNetwork ? 'No connection. Connect to the internet to choose and download lessons.' : e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = 'Could not load your classes. Please try again.';
        });
      }
    }
  }

  String _termName() {
    for (final t in _terms) {
      if ((t['id'] as num?)?.toInt() == _termId) return '${t['name']}';
    }
    return '';
  }

  List<DownloadPick> _picks() {
    final out = <DownloadPick>[];
    for (final c in _classes) {
      final cid = (c['id'] as num).toInt();
      for (final s in _subjects[cid] ?? const <Map<String, dynamic>>[]) {
        final sid = (s['id'] as num).toInt();
        if (_picked.contains('$cid:$sid')) {
          out.add(DownloadPick(cid, '${c['name']}', sid, '${s['name']}', weeks: _allWeeks ? null : {..._weeks}));
        }
      }
    }
    return out;
  }

  void _togglePick(int cid, int sid, bool on) {
    setState(() {
      on ? _picked.add('$cid:$sid') : _picked.remove('$cid:$sid');
      _weekNumbers = [];
      _weeks.clear();
    });
    if (!_allWeeks) _loadWeekNumbers();
  }

  bool _classAll(int cid) {
    final l = _subjects[cid] ?? const <Map<String, dynamic>>[];
    return l.isNotEmpty && l.every((s) => _picked.contains('$cid:${(s['id'] as num).toInt()}'));
  }

  void _toggleClass(int cid, bool on) {
    setState(() {
      for (final s in _subjects[cid] ?? const <Map<String, dynamic>>[]) {
        final k = '$cid:${(s['id'] as num).toInt()}';
        on ? _picked.add(k) : _picked.remove(k);
      }
      _weekNumbers = [];
      _weeks.clear();
    });
    if (!_allWeeks) _loadWeekNumbers();
  }

  void _selectEverything(bool on) {
    setState(() {
      _picked.clear();
      if (on) {
        for (final c in _classes) {
          final cid = (c['id'] as num).toInt();
          for (final s in _subjects[cid] ?? const <Map<String, dynamic>>[]) {
            _picked.add('$cid:${(s['id'] as num).toInt()}');
          }
        }
      }
      _weekNumbers = [];
      _weeks.clear();
    });
    if (!_allWeeks) _loadWeekNumbers();
  }

  /// The week numbers that exist for the chosen subjects, so the teacher can tick the ones to save.
  Future<void> _loadWeekNumbers() async {
    final picks = _picks();
    if (picks.isEmpty || _termId == null) {
      setState(() {
        _weekNumbers = [];
        _loadingWeeks = false;
      });
      return;
    }
    setState(() => _loadingWeeks = true);
    final ctrl = ref.read(appProvider.notifier);
    final found = <int>{};
    try {
      for (var i = 0; i < picks.length; i += 4) {
        final chunk = picks.skip(i).take(4).toList();
        final res = await Future.wait(chunk.map((p) => ctrl.authed('GET', 'lessons/weeks',
            query: {'class_id': p.classId, 'subject_id': p.subjectId, 'term_id': _termId})));
        for (final r in res) {
          for (final w in _maps((r as Map)['weeks'])) {
            final n = (w['week_number'] as num?)?.toInt();
            if (n != null) found.add(n);
          }
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _weekNumbers = found.toList()..sort();
      _weeks.removeWhere((w) => !found.contains(w));
      _loadingWeeks = false;
    });
  }

  Future<void> _download() async {
    final picks = _picks();
    if (picks.isEmpty || _termId == null) return;
    if (!_allWeeks && _weeks.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Choose at least one week, or switch to All weeks.')));
      return;
    }
    await ref.read(lessonDownloadProvider.notifier).start(media: _media, termId: _termId!, termName: _termName(), picks: picks);
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove downloaded lessons?'),
        content: const Text('The lessons, videos and audio saved on this phone will be deleted. You can download them again any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    await LessonPack.clear(OfflineStore.scopeOf(ref.read(appProvider)));
    ref.invalidate(lessonPackSummaryProvider);
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Downloaded lessons removed.')));
    }
  }

  Widget _kv(String k, String v) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 120, child: Text(k, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))),
        Expanded(child: Text(v, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
      ]),
    );
  }

  Widget _savedCard(PackSummary? s) {
    final cs = Theme.of(context).colorScheme;
    final empty = s == null || s.isEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ColorTile(empty ? Icons.cloud_off : Icons.offline_pin, color: empty ? Colors.grey : Colors.green.shade600, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(empty ? 'Nothing saved yet' : (s.complete ? 'Saved on this phone' : 'Partly saved'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              Text(
                  empty
                      ? 'Choose the classes, subjects and weeks to read without internet.'
                      : (s.complete ? 'You can open these lessons without internet.' : 'The last download did not finish. Choose it again below to finish it.'),
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            ]),
          ),
        ]),
        if (!empty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              if (s.term.isNotEmpty) _kv('Term', s.term),
              _kv('Subjects', '${s.subjects}'),
              _kv('Lesson notes', '${s.notes}'),
              _kv('Videos and audio', s.mediaFiles == 0 ? 'None saved' : '${s.mediaFiles} files, ${_size(s.mediaBytes)}'),
              _kv('Last updated', lessonPackWhen(s.savedAt!)),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _subjectRow(SubjectProgress p) {
    final cs = Theme.of(context).colorScheme;
    final shown = p.total == 0 ? 0 : math.min(p.done, p.total);
    Widget icon;
    if (p.status == 'done') {
      icon = Icon(Icons.check_circle, size: 22, color: Colors.green.shade600);
    } else if (p.status == 'working') {
      icon = const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4));
    } else {
      icon = Icon(Icons.schedule, size: 22, color: cs.onSurfaceVariant);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(p.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
              const SizedBox(width: 8),
              Text(p.total == 0 ? (p.status == 'done' ? 'Nothing yet' : '') : '$shown / ${p.total}',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ]),
            if (p.total > 0) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(minHeight: 6, value: p.status == 'done' ? 1 : shown / p.total),
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _progressCard(DownloadState d) {
    final cs = Theme.of(context).colorScheme;
    final total = d.total;
    final shown = total == 0 ? 0 : math.min(d.done, total);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(d.running ? 'Downloading' : 'Last download', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          if (total > 0) Text('$shown of $total lessons', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(minHeight: 8, value: total == 0 ? (d.running ? null : 0) : shown / total),
        ),
        if (d.stage.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(d.stage, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ],
        if (d.media && d.mediaTotal > 0) ...[
          const SizedBox(height: 4),
          Text('Videos and audio: ${d.mediaDone} of ${d.mediaTotal}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ],
        if (d.subjects.isNotEmpty) ...[
          const SizedBox(height: 10),
          Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
          const SizedBox(height: 4),
          for (final p in d.subjects) _subjectRow(p),
        ],
      ]),
    );
  }

  Widget _chooser(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_loading) {
      return const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: CircularProgressIndicator()));
    }
    if (_loadError != null) {
      return Column(children: [
        ErrorBox(_loadError!),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
      ]);
    }
    if (_classes.isEmpty) {
      return const InfoChip('You have no classes or subjects assigned yet, so there is nothing to download.');
    }
    final total = _subjects.values.fold<int>(0, (a, l) => a + l.length);
    final allOn = total > 0 && _picked.length == total;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_termName().isNotEmpty) InfoChip('Term: ${_termName()} (the term your school has set for lessons)'),
      const SizedBox(height: 12),
      Row(children: [
        const Expanded(child: Text('Classes and subjects', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
        TextButton(onPressed: () => _selectEverything(!allOn), child: Text(allOn ? 'Clear all' : 'Select all')),
      ]),
      for (final c in _classes)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Column(children: [
            CheckboxListTile(
              value: _classAll((c['id'] as num).toInt()),
              onChanged: (_subjects[(c['id'] as num).toInt()] ?? const []).isEmpty ? null : (v) => _toggleClass((c['id'] as num).toInt(), v == true),
              title: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${(_subjects[(c['id'] as num).toInt()] ?? const []).length} subjects', style: const TextStyle(fontSize: 12)),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            for (final sub in _subjects[(c['id'] as num).toInt()] ?? const <Map<String, dynamic>>[])
              CheckboxListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 36, right: 16),
                value: _picked.contains('${(c['id'] as num).toInt()}:${(sub['id'] as num).toInt()}'),
                onChanged: (v) => _togglePick((c['id'] as num).toInt(), (sub['id'] as num).toInt(), v == true),
                title: Text('${sub['name']}'),
                controlAffinity: ListTileControlAffinity.leading,
              ),
          ]),
        ),
      const SizedBox(height: 6),
      const Text('Weeks', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        ChoiceChip(
          label: const Text('All weeks'),
          selected: _allWeeks,
          onSelected: (_) => setState(() => _allWeeks = true),
        ),
        ChoiceChip(
          label: const Text('Choose weeks'),
          selected: !_allWeeks,
          onSelected: (_) {
            setState(() => _allWeeks = false);
            _loadWeekNumbers();
          },
        ),
      ]),
      if (!_allWeeks) ...[
        const SizedBox(height: 10),
        if (_picked.isEmpty)
          Text('Choose at least one subject above to see its weeks.', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))
        else if (_loadingWeeks)
          const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)))
        else if (_weekNumbers.isEmpty)
          Text('No weeks have been created for these subjects yet.', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))
        else
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final n in _weekNumbers)
              FilterChip(
                label: Text('Week $n'),
                selected: _weeks.contains(n),
                onSelected: (v) => setState(() => v ? _weeks.add(n) : _weeks.remove(n)),
              ),
          ]),
      ],
      const SizedBox(height: 14),
      SettingsGroup(
        title: 'What to save',
        hint: 'Lesson notes are always saved. Choose whether to include the files too.',
        icon: Icons.tune,
        children: [
          SwitchRow(
            title: 'Videos and audio files',
            subtitle: 'Uses more data and storage. YouTube links are kept as links and still need internet.',
            icon: Icons.smart_display_outlined,
            value: _media,
            onChanged: (v) => setState(() => _media = v),
          ),
        ],
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(lessonDownloadProvider);
    final sum = ref.watch(lessonPackSummaryProvider).valueOrNull;
    final hasSaved = sum != null && !sum.isEmpty;
    final cs = Theme.of(context).colorScheme;
    final count = _picked.length;
    return Scaffold(
      body: Column(children: [
        _ldHeader(context),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            _savedCard(sum),
            const SizedBox(height: 14),
            if (d.error != null) ...[ErrorBox(d.error!), const SizedBox(height: 12)],
            if (d.result != null && !d.running) ...[InfoChip(d.result!), const SizedBox(height: 12)],
            if (d.running) ...[
              OutlinedButton.icon(
                onPressed: () => ref.read(lessonDownloadProvider.notifier).stop(),
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('Stop'),
              ),
              const SizedBox(height: 6),
              Text('Keep the app open and stay connected while it downloads.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ] else ...[
              _chooser(context),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: (count == 0 || _loading || _loadError != null) ? null : _download,
                icon: const Icon(Icons.download),
                label: Text(count == 0 ? 'Choose what to download' : 'Download $count ${count == 1 ? 'subject' : 'subjects'}'),
              ),
              const SizedBox(height: 6),
              Text('Lessons already saved are kept. Downloading more adds to them.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ],
            if (d.subjects.isNotEmpty) ...[const SizedBox(height: 16), _progressCard(d)],
            if (hasSaved && !d.running) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _remove,
                icon: Icon(Icons.delete_outline, color: cs.error),
                label: Text('Remove downloads from this phone', style: TextStyle(color: cs.error)),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}
