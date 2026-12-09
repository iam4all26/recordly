import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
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

  Future<void> _init() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('lessons/classes') as Map);
      _classes = _maps(d['classes']);
      _terms = _maps(d['terms']);
      _termId = (d['current_term_id'] as num?)?.toInt();
      _currentTermId = _termId;
      _canPickTerm = d['can_pick_term'] == true;
      _canSetTerm = d['can_set_term'] == true;
      _canWrite = d['can_write'] == true;
      if (_classes.isNotEmpty) _classId = _classes.first['id'] as int;
      if (mounted) setState(() => _loading = false);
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
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(Icons.event_note, color: cs.onPrimaryContainer),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Current term for teachers', style: TextStyle(fontSize: 12, color: cs.onPrimaryContainer)),
            Text(_termName(_currentTermId), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: cs.onPrimaryContainer)),
          ]),
        ),
        if (_canSetTerm)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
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
          await _ctrl.cachedGet('lessons/subjects', query: {'class_id': _classId}) as Map);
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
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('lessons/weeks',
          query: {'class_id': _classId, 'subject_id': _subjectId, 'term_id': _termId}) as Map);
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
          await _ctrl.cachedGet('lessons/topics', query: {'week_id': weekId}) as Map);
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

  Future<void> _open(int weekId, Map<String, dynamic> topic) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => LessonNoteScreen(topic: topic)),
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
        return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: AccentIcon(Icons.article, color: _statusColor(context, status), size: 40),
      title: Text(t['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _StatusChip(status),
          if (t['author'] != null) Text(t['author'].toString(), style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
      trailing: t['can_edit'] == true
          ? IconButton(tooltip: 'Write or edit', icon: const Icon(Icons.edit_outlined), onPressed: () => _write(weekId, t))
          : (hasText ? const Icon(Icons.chevron_right) : null),
      onTap: hasText
          ? () => _open(weekId, t)
          : t['can_edit'] == true
              ? () => _write(weekId, t)
              : () => _snack(t['note_id'] == null
              ? 'No lesson note has been written for this topic yet.'
              : 'This note is not available to you yet.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lesson notes'), actions: [
        if (_canWrite && _classId != null && _subjectId != null)
          IconButton(
            tooltip: 'Lesson planner',
            icon: const Icon(Icons.edit_note),
            onPressed: () async {
              final changed = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => LessonPlannerScreen(classId: _classId!, subjectId: _subjectId!)),
              );
              if (changed == true) await _loadWeeks();
            },
          ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _classes.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: _error != null
                      ? ErrorBox(_error!)
                      : const Text('You have no classes assigned yet. Please contact the school administrator.'),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _termBanner(context),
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
    );
  }
}

/// Reads one lesson note. Admin and head teacher can approve or reject a note waiting for review.
class LessonNoteScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> topic;
  const LessonNoteScreen({super.key, required this.topic});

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
    return Scaffold(
      appBar: AppBar(title: const Text('Lesson note'), actions: [
        if (widget.topic['note_id'] != null && (t['text'] ?? '').toString().isNotEmpty)
          PdfButton(path: 'lessons/note/pdf', query: () => {'note_id': widget.topic['note_id']}, dialogTitle: 'Save lesson note'),
      ]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(t['title'].toString(),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _StatusChip(status),
            if (t['author'] != null) Text(t['author'].toString()),
          ]),
          if (feedback.isNotEmpty) ...[
            const SizedBox(height: 12),
            ErrorBox('Feedback: $feedback'),
          ],
                    const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: SelectableText(t['text'].toString(),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5)),
              ),
            ),
          ),
        ],
      ),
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
