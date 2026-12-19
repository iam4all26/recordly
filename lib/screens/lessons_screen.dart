import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/lesson_pack.dart';
import '../core/offline.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'lesson_download_screen.dart';
import 'lesson_html.dart';
import 'lesson_writer_screens.dart';
import 'widgets.dart';

Color _statusColor(BuildContext c, String? s) {
  switch (s) {
    case 'approved':
      return Colors.green.shade600;
    case 'pending':
      return Colors.orange.shade700;
    case 'rejected':
      return Colors.red.shade600;
    default:
      return Theme.of(c).colorScheme.outline;
  }
}

String _statusLabel(String? s) {
  switch (s) {
    case 'approved':
      return 'Approved';
    case 'pending':
      return 'Waiting for review';
    case 'rejected':
      return 'Rejected';
    case 'draft':
      return 'Draft';
    default:
      return 'No note yet';
  }
}

class _StatusChip extends StatelessWidget {
  final String? status;
  const _StatusChip(this.status);

  @override
  Widget build(BuildContext context) {
    final c = _statusColor(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
                color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(_statusLabel(status),
          style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Gradient page header used by the lesson note screens.
class _LessonHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> actions;
  const _LessonHeader({required this.title, required this.subtitle, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return CurvedHeader(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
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
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            ...actions,
          ]),
        ),
      ),
    );
  }
}

/// A small label + value box (Class, Term, Week ...).
class LessonMetaBox extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const LessonMetaBox(this.icon, this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: cs.primary),
        const SizedBox(width: 8),
        Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
            Text(value.isEmpty ? '-' : value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          ]),
        ),
      ]),
    );
  }
}

/// Shows the note text: "# Heading" lines become tinted section headers, "- " bullets and "1. " steps get markers.
class LessonNoteBody extends StatelessWidget {
  final String text;
  const LessonNoteBody(this.text, {super.key});

  List<InlineSpan> _spans(String line, TextStyle base) {
    final out = <InlineSpan>[];
    final parts = line.split('**');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      out.add(TextSpan(text: parts[i], style: i.isOdd ? base.copyWith(fontWeight: FontWeight.w800) : base));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = Theme.of(context).textTheme.bodyLarge!.copyWith(height: 1.5);
    final children = <Widget>[];
    var sec = 0;
    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        children.add(const SizedBox(height: 6));
        continue;
      }
      if (line.startsWith('#')) {
        final accent = accentAt(sec++);
        children.add(Container(
          margin: const EdgeInsets.only(top: 10, bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Container(width: 4, height: 18, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 10),
            Expanded(child: Text(line.replaceFirst(RegExp(r'^#+\s*'), ''), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: accent))),
          ]),
        ));
        continue;
      }
      final num = RegExp(r'^(\d+)\.\s+(.*)$').firstMatch(line);
      if (num != null) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
              child: Text(num.group(1)!, style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w800, fontSize: 12)),
            ),
            const SizedBox(width: 10),
            Expanded(child: SelectableText.rich(TextSpan(children: _spans(num.group(2)!, base)))),
          ]),
        ));
        continue;
      }
      if (line.startsWith('- ')) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 6, left: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 9, right: 10),
              child: Container(width: 7, height: 7, decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle)),
            ),
            Expanded(child: SelectableText.rich(TextSpan(children: _spans(line.substring(2), base)))),
          ]),
        ));
        continue;
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: SelectableText.rich(TextSpan(children: _spans(line, base))),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }
}

/// The download offer is shown once each time the app is opened.
bool _lessonsAsked = false;

class LessonsScreen extends ConsumerStatefulWidget {
  const LessonsScreen({super.key});

  @override
  ConsumerState<LessonsScreen> createState() => _LessonsScreenState();
}

class _LessonsScreenState extends ConsumerState<LessonsScreen> {
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _subjects = [];
  List<Map<String, dynamic>> _terms = [];
  List<Map<String, dynamic>> _weeks = [];
  final Map<int, List<Map<String, dynamic>>> _topics = {};
  final Set<int> _loadingWeeks = {};
  int? _classId;
  int? _subjectId;
  int? _termId;
  bool _canPickTerm = false;
  bool _canSetTerm = false;
  int? _currentTermId; // the term teachers work in (set by the admin)
  bool _settingTerm = false;
  bool _canWrite = false;
  bool _loading = true;
  bool _loadingWeeksList = false;
  String? _error;
  String? _info;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _init();
  }

  List<Map<String, dynamic>> _maps(dynamic l) => ((l as List?) ?? const [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  /// Reads a lesson page. Online it is read live (and a saved copy is refreshed). Without a connection it comes from the
  /// downloaded lessons, then from the quick copy of pages opened before.
  Future<dynamic> _lget(String path, [Map<String, dynamic>? query]) async {
    final app = ref.read(appProvider);
    final scope = OfflineStore.scopeOf(app);
    final packKey = LessonPack.key(path, query);
    final quickKey = OfflineStore.cacheKey(app, path, query);
    final prefs = ref.read(prefsProvider);
    try {
      final d = await _ctrl.authed('GET', path, query: query);
      await OfflineStore.putCache(prefs, quickKey, d);
      ref.read(staleProvider.notifier).state = null;
      unawaited(LessonPack.refresh(scope, packKey, d));
      return d;
    } on ApiException catch (e) {
      if (!e.isNetwork) rethrow;
      final hit = await LessonPack.get(scope, packKey);
      if (hit != null) {
        ref.read(staleProvider.notifier).state = hit.time;
        return hit.data;
      }
      final quick = OfflineStore.getCache(prefs, quickKey);
      if (quick != null) {
        ref.read(staleProvider.notifier).state = quick.time;
        return quick.data;
      }
      throw ApiException(0, 'network',
          'No connection, and this has not been downloaded or opened on this phone before. Connect to the internet and try again.');
    }
  }

  /// Offers to save all the teacher's lessons for offline use (once each time the app is opened).
  void _maybeAskDownload() {
    if (_lessonsAsked || _classes.isEmpty || ref.read(staleProvider) != null) return;
    _lessonsAsked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || ref.read(lessonDownloadProvider).running) return;
      final s = await LessonPack.summary(OfflineStore.scopeOf(ref.read(appProvider)));
      final old = s.savedAt != null && DateTime.now().difference(s.savedAt!).inDays >= 14;
      if (!mounted || (!s.isEmpty && s.complete && !old)) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(s.isEmpty ? 'Download your lessons?' : 'Update your downloaded lessons?'),
          content: Text(s.isEmpty
              ? 'Save all your lesson notes, videos and audio for your classes and subjects on this phone, so you can use them without internet. You can update them any time from the Offline lessons card.'
              : 'Your saved lessons are ${s.complete ? 'more than two weeks old' : 'not complete'}. Update them so you have the latest lessons without internet.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Later')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s.isEmpty ? 'Download now' : 'Update now')),
          ],
        ),
      );
      if (go == true && mounted) {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LessonDownloadScreen(autoStart: true)));
      }
    });
  }

  Widget _offlineCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dl = ref.watch(lessonDownloadProvider);
    final sum = ref.watch(lessonPackSummaryProvider).valueOrNull;
    final has = sum != null && !sum.isEmpty;
    final shown = dl.done > dl.total ? dl.total : dl.done;
    final sub = dl.running
        ? 'Downloading... $shown of ${dl.total} lessons'
        : has
            ? '${sum.notes} lesson notes saved, updated ${lessonPackWhen(sum.savedAt!)}'
            : 'Save your lessons to use them without internet';
    void open() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LessonDownloadScreen()));
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(children: [
            ColorTile(has ? Icons.offline_pin : Icons.download_for_offline, color: has ? Colors.green.shade600 : cs.primary, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Offline lessons', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ]),
            ),
            const SizedBox(width: 8),
            if (dl.running)
              const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
            else
              FilledButton.tonal(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 18)),
                onPressed: open,
                child: Text(has ? 'Manage' : 'Download'),
              ),
          ]),
        ),
      ),
    );
  }

  Future<void> _init() async {
    try {
      final d = Map<String, dynamic>.from(await _lget('lessons/classes') as Map);
      _classes = _maps(d['classes']);
      _terms = _maps(d['terms']);
      _termId = (d['current_term_id'] as num?)?.toInt();
      _currentTermId = _termId;
      _canPickTerm = d['can_pick_term'] == true;
      _canSetTerm = d['can_set_term'] == true;
      _canWrite = d['can_write'] == true;
      if (_classes.isNotEmpty) _classId = _classes.first['id'] as int;
      if (mounted) setState(() => _loading = false);
      _maybeAskDownload();
      if (_classId != null) await _loadSubjects();
    } on ApiException catch (e) {
      if (mounted) setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  String _termName(int? id) {
    for (final t in _terms) {
      if ((t['id'] as num?)?.toInt() == id) return '${t['name']}';
    }
    return 'Not set';
  }

  Future<void> _changeTerm() async {
    final pick = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Term for teachers', style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('Teachers write and read lesson notes in this term.'),
          const SizedBox(height: 10),
          for (final t in _terms)
            ListTile(
              title: Text('${t['name']}'),
              trailing: (t['id'] as num).toInt() == _currentTermId ? const Icon(Icons.check_circle) : null,
              onTap: () => Navigator.pop(c, (t['id'] as num).toInt()),
            ),
        ]),
      )),
    );
    if (pick == null || pick == _currentTermId) return;
    setState(() => _settingTerm = true);
    try {
      await _ctrl.authed('POST', 'lessons/term/set', body: {'term_id': pick});
      _currentTermId = pick;
      _termId = pick;
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('Teachers now work in ${_termName(pick)}.')));
      }
      if (_subjectId != null) _loadWeeks();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save. Check your connection.')));
    }
    if (mounted) setState(() => _settingTerm = false);
  }

  Widget _termBanner(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(children: [
        ColorTile(Icons.event_note, color: cs.primary, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Current term for teachers', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            Text(_termName(_currentTermId), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          ]),
        ),
        if (_canSetTerm)
          FilledButton.tonal(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 18)),
            onPressed: _settingTerm ? null : _changeTerm,
            child: _settingTerm ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Change'),
          ),
      ]),
    );
  }

  Future<void> _loadSubjects() async {
    setState(() {
      _subjects = [];
      _subjectId = null;
      _weeks = [];
      _topics.clear();
      _info = null;
      _error = null;
      _loadingWeeksList = true;
    });
    try {
      final d = Map<String, dynamic>.from(
          await _lget('lessons/subjects', {'class_id': _classId}) as Map);
      _subjects = _maps(d['subjects']);
      if (_subjects.isEmpty) _info = 'No subjects are assigned to you in this class.';
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loadingWeeksList = false);
  }

  Future<void> _loadWeeks() async {
    if (_classId == null || _subjectId == null) return;
    setState(() {
      _weeks = [];
      _topics.clear();
      _info = null;
      _error = null;
      _loadingWeeksList = true;
    });
    try {
      final d = Map<String, dynamic>.from(await _lget('lessons/weeks',
          {'class_id': _classId, 'subject_id': _subjectId, 'term_id': _termId}) as Map);
      _termId = (d['term_id'] as num?)?.toInt() ?? _termId;
      _weeks = _maps(d['weeks']);
      if (_weeks.isEmpty) _info = 'No weeks have been set up for this subject and term yet.';
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loadingWeeksList = false);
  }

  Future<void> _loadTopics(int weekId, {bool force = false}) async {
    if (!force && (_topics.containsKey(weekId) || _loadingWeeks.contains(weekId))) return;
    setState(() => _loadingWeeks.add(weekId));
    try {
      final d = Map<String, dynamic>.from(
          await _lget('lessons/topics', {'week_id': weekId}) as Map);
      _topics[weekId] = _maps(d['topics']);
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _loadingWeeks.remove(weekId));
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  String _nameOf(List<Map<String, dynamic>> l, int? id) {
    for (final e in l) {
      if ((e['id'] as num?)?.toInt() == id) return '${e['name']}';
    }
    return '';
  }

  Future<void> _open(int weekId, Map<String, dynamic> topic) async {
    var week = '';
    for (final w in _weeks) {
      if ((w['id'] as num?)?.toInt() == weekId) week = '${w['week_number']}';
    }
    final meta = {
      'class': _nameOf(_classes, _classId),
      'subject': _nameOf(_subjects, _subjectId),
      'term': _nameOf(_terms, _termId),
      'week': week,
    };
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => LessonNoteScreen(topic: topic, meta: meta)),
    );
    if (changed == true) await _loadTopics(weekId, force: true);
  }

  Future<void> _write(int weekId, Map<String, dynamic> topic) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => LessonEditorScreen(topicId: (topic['topic_id'] as num).toInt())),
    );
    if (saved == true) await _loadTopics(weekId, force: true);
  }

  Widget _topicTile(int weekId, Map<String, dynamic> t) {
    final status = t['status']?.toString();
    final hasText = (t['text'] ?? '').toString().isNotEmpty;
    final color = _statusColor(context, status);
    return InkWell(
      onTap: hasText
          ? () => _open(weekId, t)
          : t['can_edit'] == true
              ? () => _write(weekId, t)
              : () => _snack(t['note_id'] == null
                  ? 'No lesson note has been written for this topic yet.'
                  : 'This note is not available to you yet.'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(children: [
          ColorTile(Icons.article, color: color, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                _StatusChip(status),
                if (t['author'] != null) Text(t['author'].toString(), style: Theme.of(context).textTheme.bodySmall),
              ]),
            ]),
          ),
          if (t['can_edit'] == true)
            IconButton(tooltip: 'Write or edit', icon: const Icon(Icons.edit_outlined), onPressed: () => _write(weekId, t))
          else if (hasText)
            const Padding(padding: EdgeInsets.only(right: 8), child: ChevronPill()),
        ]),
      ),
    );
  }

  Future<void> _openPlanner() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => LessonPlannerScreen(classId: _classId!, subjectId: _subjectId!)),
    );
    if (changed == true) await _loadWeeks();
  }

  @override
  Widget build(BuildContext context) {
    final canCreate = _canWrite && _classId != null && _subjectId != null;
    return Scaffold(
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: _openPlanner,
              icon: const Icon(Icons.add),
              label: const Text('Create Lesson Note'),
            )
          : null,
      body: Column(children: [
        const _LessonHeader(title: 'Lesson Notes', subtitle: 'Manage your weekly lesson notes'),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _classes.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: _error != null
                          ? ErrorBox(_error!)
                          : const Text('You have no classes assigned yet. Please contact the school administrator.'),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                      children: [
                    _termBanner(context),
                    _offlineCard(context),
                    PickField<int>(
                      value: _classId,
                      decoration: const InputDecoration(labelText: 'Class'),
                      items: [
                        for (final c in _classes)
                          DropdownMenuItem(value: c['id'] as int, child: Text(c['name'].toString())),
                      ],
                      onChanged: (v) {
                        if (v == null || v == _classId) return;
                        setState(() => _classId = v);
                        _loadSubjects();
                      },
                    ),
                    const SizedBox(height: 12),
                    PickField<int>(
                      value: _subjectId,
                      decoration: const InputDecoration(labelText: 'Subject'),
                      items: [
                        for (final s in _subjects)
                          DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString())),
                      ],
                      onChanged: _subjects.isEmpty
                          ? null
                          : (v) {
                              if (v == null) return;
                              setState(() => _subjectId = v);
                              _loadWeeks();
                            },
                    ),
                    if (_canPickTerm) ...[
                      const SizedBox(height: 12),
                      PickField<int>(
                        value: _termId,
                        decoration: const InputDecoration(labelText: 'Term'),
                        items: [
                          for (final t in _terms)
                            DropdownMenuItem(value: t['id'] as int, child: Text(t['name'].toString())),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _termId = v);
                          _loadWeeks();
                        },
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (_error != null) ErrorBox(_error!),
                    if (_info != null) Text(_info!),
                    if (_loadingWeeksList)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    for (final w in _weeks)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: ExpansionTile(
                            key: PageStorageKey('week_${w['id']}'),
                            shape: const Border(),
                            collapsedShape: const Border(),
                            leading: AccentIcon(Icons.calendar_today, color: Theme.of(context).colorScheme.primary, size: 38),
                            title: Text('Week ${w['week_number']}',
                                style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text('${w['topic_count']} topic${w['topic_count'] == 1 ? '' : 's'}'),
                            onExpansionChanged: (open) {
                              if (open) _loadTopics(w['id'] as int);
                            },
                            children: [
                              if (_loadingWeeks.contains(w['id']))
                                const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Center(child: CircularProgressIndicator()),
                                )
                              else if ((_topics[w['id']] ?? const []).isEmpty)
                                const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Text('No topics in this week.'),
                                )
                              else
                                for (final t in _topics[w['id']]!) _topicTile(w['id'] as int, t),
                            ],
                          ),
                        ),
                      ),
                      ],
                    ),
        ),
      ]),
    );
  }
}

/// Reads one lesson note. Admin and head teacher can approve or reject a note waiting for review.
class LessonNoteScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> topic;
  final Map<String, String> meta; // class, subject, term, week
  const LessonNoteScreen({super.key, required this.topic, this.meta = const {}});

  @override
  ConsumerState<LessonNoteScreen> createState() => _LessonNoteScreenState();
}

class _LessonNoteScreenState extends ConsumerState<LessonNoteScreen> {
  bool _busy = false;

  Future<void> _review(String action, {String reason = ''}) async {
    setState(() => _busy = true);
    try {
      await ref.read(appProvider.notifier).authed('POST', 'lessons/review', body: {
        'note_id': widget.topic['note_id'],
        'action': action,
        'reason': reason,
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _reject() async {
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reject this note'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          maxLength: 1000,
          decoration: const InputDecoration(
            labelText: 'What should the teacher fix?',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(c, ctrl.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (reason == null) return;
    if (reason.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('Please give a reason.')));
      }
      return;
    }
    await _review('reject', reason: reason);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.topic;
    final canReview = t['can_review'] == true;
    final status = t['status']?.toString();
    final feedback = (t['feedback'] ?? '').toString();
    final m = widget.meta;
    final hasPdf = widget.topic['note_id'] != null && (t['text'] ?? '').toString().isNotEmpty;
    return Scaffold(
      body: Column(children: [
        _LessonHeader(
          title: t['title'].toString(),
          subtitle: [
            if ((m['subject'] ?? '').isNotEmpty) m['subject']!,
            if ((m['class'] ?? '').isNotEmpty) m['class']!,
            if ((m['week'] ?? '').isNotEmpty) 'Week ${m['week']}',
          ].join('  |  '),
          actions: [
            if (hasPdf)
              Theme(
                data: Theme.of(context).copyWith(
                  iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: Colors.white)),
                ),
                child: PdfButton(path: 'lessons/note/pdf', query: () => {'note_id': widget.topic['note_id']}, dialogTitle: 'Save lesson note'),
              ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                _StatusChip(status),
                if (t['author'] != null) Text('by ${t['author']}', style: Theme.of(context).textTheme.bodyMedium),
              ]),
              if (m.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if ((m['class'] ?? '').isNotEmpty) LessonMetaBox(Icons.class_outlined, 'Class', m['class']!),
                  if ((m['term'] ?? '').isNotEmpty) LessonMetaBox(Icons.event_note, 'Term', m['term']!),
                  if ((m['week'] ?? '').isNotEmpty) LessonMetaBox(Icons.calendar_today, 'Week', m['week']!),
                  if ((m['subject'] ?? '').isNotEmpty) LessonMetaBox(Icons.menu_book_outlined, 'Subject', m['subject']!),
                ]),
              ],
              if (feedback.isNotEmpty) ...[
                const SizedBox(height: 12),
                ErrorBox('Feedback: $feedback'),
              ],
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5)),
                ),
                child: (t['html'] ?? '').toString().trim().isNotEmpty
                    ? LessonHtml(t['html'].toString())
                    : LessonNoteBody(t['text'].toString()),
              ),
            ],
          ),
        ),
      ]),
      bottomNavigationBar: canReview
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: _busy ? null : _reject,
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy ? null : () => _review('approve'),
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5))
                          : const Text('Approve'),
                    ),
                  ),
                ]),
              ),
            )
          : null,
    );
  }
}
