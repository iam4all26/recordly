import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../cbt_exam/cbt_monitor_screen.dart';
import '../cbt_exam/cbt_rules_sheet.dart';
import '../cbt_exam/cbt_activity_screen.dart';
import '../cbt_exam/cbt_report_screen.dart';
import 'cbt_question_edit.dart';
import 'cbt_review_screen.dart';
import 'widgets.dart';

/// Standard header: back tile, title, subtitle and a large faint icon.
Widget _cbtHeader(BuildContext context, String title, String subtitle, IconData icon) {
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
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

String _cbtMsg(Object e, String fallback) => e is ApiException ? (e.isNetwork ? 'No connection. Check your internet and try again.' : e.message) : fallback;

List<Map<String, dynamic>> _cbtList(dynamic v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

const _cbtMon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "2026-01-10 09:00:00" -> "10 Jan 2026, 09:00"
String _cbtWhen(dynamic v) {
  final s = '$v';
  if (s.length < 16) return s;
  final m = int.tryParse(s.substring(5, 7)) ?? 1;
  return '${int.tryParse(s.substring(8, 10)) ?? 0} ${_cbtMon[(m < 1 || m > 12) ? 0 : m - 1]} ${s.substring(0, 4)}, ${s.substring(11, 16)}';
}

String _cbtTwo(int n) => n.toString().padLeft(2, '0');
String _cbtStamp(DateTime d) => '${d.year}-${_cbtTwo(d.month)}-${_cbtTwo(d.day)} ${_cbtTwo(d.hour)}:${_cbtTwo(d.minute)}:00';

Widget _cbtCard(BuildContext context, List<Widget> children, {VoidCallback? onTap}) {
  final cs = Theme.of(context).colorScheme;
  return InkWell(
    borderRadius: BorderRadius.circular(22),
    onTap: onTap,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    ),
  );
}

Widget _cbtChip(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
    );

/// Picks a start and an end date and time, then saves the exam window. Returns a message to show, or null when cancelled.
Future<String?> cbtPickSchedule(BuildContext context, WidgetRef ref, Map<String, dynamic> exam) async {
  DateTime? parse(dynamic v) => DateTime.tryParse('$v'.replaceFirst(' ', 'T'));
  final now = DateTime.now();
  final cur = exam['scheduled'] == true ? parse(exam['start_date']) : null;
  final startDay = await showDatePicker(
    context: context,
    helpText: 'Start date',
    initialDate: cur ?? now,
    firstDate: DateTime(now.year - 1),
    lastDate: DateTime(now.year + 3),
  );
  if (startDay == null || !context.mounted) return null;
  final startT = await showTimePicker(context: context, helpText: 'Opens at', initialTime: cur != null ? TimeOfDay.fromDateTime(cur) : const TimeOfDay(hour: 9, minute: 0));
  if (startT == null || !context.mounted) return null;
  final curEnd = exam['scheduled'] == true ? parse(exam['end_date']) : null;
  final startOnly = DateTime(startDay.year, startDay.month, startDay.day);
  final endDay = await showDatePicker(
    context: context,
    helpText: 'End date',
    initialDate: curEnd != null && !DateTime(curEnd.year, curEnd.month, curEnd.day).isBefore(startOnly) ? curEnd : startOnly,
    firstDate: startOnly,
    lastDate: DateTime(now.year + 3),
  );
  if (endDay == null || !context.mounted) return null;
  final endT = await showTimePicker(
    context: context,
    helpText: 'Closes at',
    initialTime: curEnd != null ? TimeOfDay.fromDateTime(curEnd) : TimeOfDay(hour: (startT.hour + 1) % 24, minute: startT.minute),
  );
  if (endT == null) return null;
  final start = DateTime(startDay.year, startDay.month, startDay.day, startT.hour, startT.minute);
  final end = DateTime(endDay.year, endDay.month, endDay.day, endT.hour, endT.minute);
  if (!end.isAfter(start)) return 'The end must be after the start.';
  try {
    final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'cbt/schedule', body: {
      'exam_id': exam['id'],
      'start_date': _cbtStamp(start),
      'end_date': _cbtStamp(end),
    }) as Map);
    return d['warning'] != null ? '${d['warning']}' : 'Exam schedule updated successfully!';
  } catch (e) {
    return _cbtMsg(e, 'Could not save the schedule.');
  }
}

Future<bool> _cbtConfirm(BuildContext context, String title, String body) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
      ],
    ),
  );
  return ok == true;
}

/// CBT exam manager: list the term's exams, create one, delete one, open its questions or set its schedule.
class CbtExamsScreen extends ConsumerStatefulWidget {
  const CbtExamsScreen({super.key});

  @override
  ConsumerState<CbtExamsScreen> createState() => _CbtExamsScreenState();
}

class _CbtExamsScreenState extends ConsumerState<CbtExamsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _sessions = [], _terms = [], _exams = [], _targets = [];
  int? _sessionId, _termId;
  bool _lockCbt = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool sessionChanged = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = <String, dynamic>{};
      if (_sessionId != null) q['session_id'] = _sessionId;
      if (!sessionChanged && _termId != null) q['term_id'] = _termId;
      if (sessionChanged) q['term_id'] = 0;
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'cbt/exams', query: q) as Map);
      _sessions = _cbtList(d['sessions']);
      _terms = _cbtList(d['terms']);
      _exams = _cbtList(d['exams']);
      _targets = _cbtList(d['targets']);
      _lockCbt = d['lock_cbt_marks'] != false;
      _sessionId = (d['session_id'] as num?)?.toInt();
      final t = (d['term_id'] as num?)?.toInt() ?? 0;
      _termId = t > 0 ? t : null;
    } catch (e) {
      _error = _cbtMsg(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _create() async {
    final id = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CreateExamSheet(terms: _terms, termId: _termId, targets: _targets),
    );
    if (id == null || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CbtQuestionsScreen(examId: id)));
    _load();
  }

  Future<void> _setLock(bool v) async {
    final old = _lockCbt;
    setState(() => _lockCbt = v);
    try {
      await ref.read(appProvider.notifier).authed('POST', 'cbt/settings', body: {'lock_cbt_marks': v});
    } catch (e) {
      if (mounted) setState(() => _lockCbt = old);
      _snack(_cbtMsg(e, 'Could not save. Please try again.'));
    }
  }

  Future<void> _schedule(Map<String, dynamic> e) async {
    final m = await cbtPickSchedule(context, ref, e);
    if (m == null || !mounted) return;
    _snack(m);
    _load();
  }

  Future<void> _delete(Map<String, dynamic> e) async {
    if (!await _cbtConfirm(context, 'Delete this exam?', '${e['title']} (${e['subject']}, ${e['class']}) will be deleted.')) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'cbt/exams/delete', body: {'id': e['id']});
      _exams.removeWhere((x) => x['id'] == e['id']);
      if (mounted) setState(() {});
      _snack('Item deleted successfully!');
    } catch (err) {
      _snack(_cbtMsg(err, 'Could not delete.'));
    }
  }

  String _names(Map<String, dynamic> e) {
    final l = ((e['subjects'] as List?) ?? const []).map((x) => '${(x as Map)['name']}').toList();
    return l.isEmpty ? '${e['subject']}' : l.join(', ');
  }

  void _lockedInfo() {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('This exam cannot be edited'),
        content: const Text('Students have started this exam, so its time and questions can no longer be changed. You can still change the Rules, including whether the result is shown, and extend time from Monitor.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
  }

  Future<void> _edit(Map<String, dynamic> e) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CreateExamSheet(terms: _terms, termId: _termId, targets: _targets, edit: e),
    );
    if (ok == true) _load();
  }

  Widget _exam(Map<String, dynamic> e) {
    final cs = Theme.of(context).colorScheme;
    final have = (e['question_count'] as num?)?.toInt() ?? 0, need = (e['total_questions'] as num?)?.toInt() ?? 0;
    final full = have >= need;
    return _cbtCard(
      context,
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CbtQuestionsScreen(examId: (e['id'] as num).toInt())));
        _load();
      },
      [
        Row(children: [
          Expanded(child: Text('${e['title']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          _cbtChip(e['scheduled'] == true ? 'Scheduled' : 'Not scheduled', e['scheduled'] == true ? Colors.green.shade700 : Colors.orange.shade800),
        ]),
        const SizedBox(height: 4),
        Text('${_names(e)}  |  ${e['class']}  |  ${e['term']}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        const SizedBox(height: 8),
        Text('$have / $need questions  |  ${e['duration']} mins${('${e['record_label'] ?? ''}').isEmpty ? '' : '  |  Records to ${e['record_label']} (${e['max_mark']})'}',
            style: TextStyle(fontWeight: FontWeight.w700, color: full ? Colors.green.shade700 : cs.onSurface)),
        if (e['scheduled'] == true) ...[
          const SizedBox(height: 4),
          Text('${_cbtWhen(e['start_date'])}  to  ${_cbtWhen(e['end_date'])}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ],
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: Wrap(children: [
              TextButton.icon(onPressed: () => _schedule(e), icon: const Icon(Icons.event, size: 18), label: Text(e['scheduled'] == true ? 'Reschedule' : 'Set start and end')),
              if (e['scheduled'] == true) TextButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CbtMonitorScreen(examId: (e['id'] as num).toInt(), title: '${e['title']}'))), icon: const Icon(Icons.monitor_heart_outlined, size: 18), label: const Text('Monitor')),
              if (e['scheduled'] == true) TextButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CbtReportScreen(examId: (e['id'] as num).toInt(), title: '${e['title']}'))), icon: const Icon(Icons.insights_outlined, size: 18), label: const Text('Report')),
              TextButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CbtActivityScreen(examId: (e['id'] as num).toInt(), title: '${e['title']}'))), icon: const Icon(Icons.history, size: 18), label: const Text('Activity')),
              TextButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CbtReviewScreen(examId: (e['id'] as num).toInt(), title: '${e['title']}'))), icon: const Icon(Icons.fact_check_outlined, size: 18), label: const Text('Answers')),
              TextButton.icon(onPressed: () => showCbtRulesSheet(context, examId: (e['id'] as num).toInt(), title: '${e['title']}'), icon: const Icon(Icons.rule, size: 18), label: const Text('Rules')),
              TextButton.icon(onPressed: () => e['locked'] == true ? _lockedInfo() : _edit(e), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit')),
            ]),
          ),
          IconButton(onPressed: () => _delete(e), icon: Icon(Icons.delete_outline, color: Colors.red.shade700)),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(children: [
        _cbtHeader(context, 'CBT exams', 'Create exams, add questions and schedule', Icons.computer),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              Row(children: [
                Expanded(
                  child: PickField<int>(
                    value: _sessionId,
                    decoration: const InputDecoration(labelText: 'Session'),
                    items: [for (final s in _sessions) DropdownMenuItem<int>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
                    onChanged: (v) {
                      setState(() => _sessionId = v);
                      _load(sessionChanged: true);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PickField<int>(
                    value: _termId,
                    decoration: const InputDecoration(labelText: 'Term'),
                    onClear: () {
                      _termId = null;
                      _load();
                    },
                    items: [for (final t in _terms) DropdownMenuItem<int>(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
                    onChanged: (v) {
                      setState(() => _termId = v);
                      _load();
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(onPressed: _terms.isEmpty ? null : _create, icon: const Icon(Icons.add), label: const Text('Create new exam')),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: !_lockCbt,
                onChanged: _loading ? null : (v) => _setLock(!v),
                title: const Text('Teachers can change marks recorded by a CBT'),
                subtitle: const Text('Off by default. Admins can always change them.'),
              ),
              const SizedBox(height: 8),
              if (_error != null) ErrorBox(_error!),
              if (_loading)
                const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
              else if (_exams.isEmpty && _error == null)
                Padding(
                  padding: const EdgeInsets.all(30),
                  child: Center(child: Text('No exams for this term yet.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
                )
              else
                ..._exams.map(_exam),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _CreateExamSheet extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> terms;
  final int? termId;
  final List<Map<String, dynamic>> targets;
  final Map<String, dynamic>? edit;
  const _CreateExamSheet({required this.terms, required this.termId, required this.targets, this.edit});

  @override
  ConsumerState<_CreateExamSheet> createState() => _CreateExamSheetState();
}

class _CreateExamSheetState extends ConsumerState<_CreateExamSheet> {
  List<Map<String, dynamic>> _classes = [], _subjects = [];
  int? _termId, _classId;
  String? _recordTo;
  // subject id -> number of questions (ticked subjects only)
  final Map<int, TextEditingController> _picked = {};
  final _title = TextEditingController();
  final _mins = TextEditingController(text: '40');
  bool _show = false, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _termId = widget.termId ?? (widget.terms.isNotEmpty ? (widget.terms.first['id'] as num).toInt() : null);
    final ed = widget.edit;
    if (ed != null) {
      _termId = (ed['term_id'] as num).toInt();
      _title.text = '${ed['title']}';
      _mins.text = '${ed['duration']}';
      _recordTo = ('${ed['record_to'] ?? ''}').isEmpty ? null : '${ed['record_to']}';
      _show = ed['show_result'] == true;
      for (final s in _cbtList(ed['subjects'])) {
        _picked[(s['id'] as num).toInt()] = TextEditingController(text: '${s['q_count']}');
      }
      _pickClass((ed['class_id'] as num).toInt(), keep: true);
      return;
    }
    _loadClasses();
  }

  @override
  void dispose() {
    _title.dispose();
    _mins.dispose();
    for (final c in _picked.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadClasses() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'lessons/classes') as Map);
      _classes = _cbtList(d['classes']);
    } catch (e) {
      _error = _cbtMsg(e, 'Could not load classes.');
    }
    if (mounted) setState(() {});
  }

  Future<void> _pickClass(int? id, {bool keep = false}) async {
    setState(() {
      _classId = id;
      if (!keep) {
        for (final c in _picked.values) {
          c.dispose();
        }
        _picked.clear();
      }
      _subjects = [];
    });
    if (id == null) return;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'lessons/subjects', query: {'class_id': id}) as Map);
      _subjects = _cbtList(d['subjects']);
    } catch (e) {
      _error = _cbtMsg(e, 'Could not load subjects.');
    }
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final mins = int.tryParse(_mins.text.trim()) ?? 0;
    final subjects = [
      for (final e in _picked.entries) {'subject_id': e.key, 'q_count': int.tryParse(e.value.text.trim()) ?? 0}
    ];
    if (_termId == null || _classId == null || _recordTo == null || _title.text.trim().isEmpty || mins < 1) {
      setState(() => _error = 'All fields are required.');
      return;
    }
    if (subjects.isEmpty || subjects.any((x) => (x['q_count'] as int) < 1)) {
      setState(() => _error = 'Tick at least one subject and set its number of questions.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ed = widget.edit;
      if (ed != null) {
        await ref.read(appProvider.notifier).authed('POST', 'cbt/exams/update', body: {
          'id': ed['id'],
          'record_to': _recordTo,
          'subjects': subjects,
          'title': _title.text.trim(),
          'duration': mins,
          'show_result': _show,
        });
        if (mounted) Navigator.pop(context, true);
        return;
      }
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'cbt/exams', body: {
        'term_id': _termId,
        'class_id': _classId,
        'record_to': _recordTo,
        'subjects': subjects,
        'title': _title.text.trim(),
        'duration': mins,
        'show_result': _show,
      }) as Map);
      if (mounted) Navigator.pop(context, (d['id'] as num).toInt());
    } catch (e) {
      _error = _cbtMsg(e, 'Could not create the exam.');
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _num(TextEditingController c, String label) => Expanded(
        child: TextField(controller: c, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: InputDecoration(labelText: label)),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.edit != null ? 'Edit CBT exam' : 'Create CBT exam', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          PickField<int>(
            value: _termId,
            decoration: const InputDecoration(labelText: 'Term'),
            items: [for (final t in widget.terms) DropdownMenuItem<int>(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
            onChanged: widget.edit != null ? null : (v) => setState(() => _termId = v),
          ),
          const SizedBox(height: 12),
          PickField<int>(
            value: _classId,
            decoration: const InputDecoration(labelText: 'Class'),
            items: [for (final c in _classes) DropdownMenuItem<int>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
            onChanged: widget.edit != null ? null : _pickClass,
          ),
          const SizedBox(height: 12),
          PickField<String>(
            value: _recordTo,
            decoration: const InputDecoration(labelText: 'Record result to', helperText: 'The score goes to the score sheet by itself'),
            items: [for (final t in widget.targets) DropdownMenuItem<String>(value: '${t['key']}', child: Text('${t['label']} (out of ${t['max']})'))],
            onChanged: (v) => setState(() => _recordTo = v),
          ),
          const SizedBox(height: 12),
          Text('Subjects', style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          if (_classId == null) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Choose a class first')),
          for (final sj in _subjects)
            Row(children: [
              Checkbox(
                value: _picked.containsKey((sj['id'] as num).toInt()),
                onChanged: (v) => setState(() {
                  final id = (sj['id'] as num).toInt();
                  if (v == true) {
                    _picked[id] = TextEditingController(text: '20');
                  } else {
                    _picked.remove(id)?.dispose();
                  }
                }),
              ),
              Expanded(child: Text('${sj['name']}')),
              if (_picked.containsKey((sj['id'] as num).toInt()))
                SizedBox(
                  width: 84,
                  child: TextField(
                    controller: _picked[(sj['id'] as num).toInt()],
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Questions', isDense: true),
                  ),
                ),
            ]),
          const SizedBox(height: 12),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Exam title', hintText: 'e.g. 2nd CA Assessment')),
          const SizedBox(height: 12),
          Row(children: [_num(_mins, 'Minutes')]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _show,
            onChanged: (v) => setState(() => _show = v),
            title: const Text('Show result to student immediately after submission'),
          ),
          if (_error != null) ErrorBox(_error!),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving...' : (widget.edit != null ? 'Save changes' : 'Create and add questions'))),
          ),
        ]),
      ),
    );
  }
}

/// Questions of one exam: add by hand, generate with AI, import from the question bank, delete.
class CbtQuestionsScreen extends ConsumerStatefulWidget {
  final int examId;
  const CbtQuestionsScreen({super.key, required this.examId});

  @override
  ConsumerState<CbtQuestionsScreen> createState() => _CbtQuestionsScreenState();
}

class _CbtQuestionsScreenState extends ConsumerState<CbtQuestionsScreen> {
  bool _loading = true, _busy = false;
  String? _error;
  Map<String, dynamic> _exam = {};
  List<Map<String, dynamic>> _qs = [], _batches = [];
  int? _subjectId; // the subject being worked on

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'cbt/questions', query: {'exam_id': widget.examId, if (_subjectId != null) 'subject_id': _subjectId}) as Map);
      _subjectId = (d['subject_id'] as num?)?.toInt();
      _exam = Map<String, dynamic>.from(d['exam'] as Map);
      _qs = _cbtList(d['questions']);
      _batches = _cbtList(d['batches']);
      _error = null;
    } catch (e) {
      _error = _cbtMsg(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Map<String, dynamic> get _activeSubject {
    for (final x in (_exam['subjects'] as List?) ?? const []) {
      if ((x as Map)['id'] == _subjectId) return Map<String, dynamic>.from(x);
    }
    return {};
  }

  int get _need => (_activeSubject['q_count'] as num?)?.toInt() ?? 0;
  bool get _full => _qs.length >= _need;

  Future<void> _post(String path, Map<String, dynamic> body, String okMsg) async {
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', path, body: body) as Map);
      final added = (d['added'] as num?)?.toInt();
      _snack(added != null ? (added == 0 ? 'No usable questions were added.' : '$added question${added == 1 ? '' : 's'} added.') : okMsg);
    } catch (e) {
      _snack(_cbtMsg(e, 'Action failed. Please try again.'));
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _import() async {
    final id = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
          const Text('Import from Question Bank', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('Question bank batches for this subject. Objective questions are added in random order until the subject is full.', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 10),
          if (_batches.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No question bank for this subject yet. Create one in the AI question generator first.')),
          for (final b in _batches)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.auto_awesome),
              title: Text('${b['term']}  |  ${b['date']}'),
              subtitle: Text('${b['objective_count']} objective questions${(b['topics'] as List).isEmpty ? '' : '  |  ${(b['topics'] as List).join(', ')}'}', maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => Navigator.pop(c, (b['id'] as num).toInt()),
            ),
        ]),
      ),
    );
    if (id == null) return;
    await _post('cbt/questions/import', {'exam_id': widget.examId, 'subject_id': _subjectId, 'bank_id': id}, 'Questions imported successfully!');
  }

  Future<void> _delete(Map<String, dynamic> q) async {
    if (!await _cbtConfirm(context, 'Delete this question?', '${q['text']}')) return;
    await _post('cbt/questions/delete', {'id': q['id']}, 'Item deleted successfully!');
  }

  Future<void> _edit(Map<String, dynamic> q) async {
    final body = await showQuestionEditSheet(context, q);
    if (body == null || !mounted) return;
    await _post('cbt/questions/update', body, 'Question updated.');
  }

  Widget _q(Map<String, dynamic> q) {
    final cs = Theme.of(context).colorScheme;
    Widget opt(String k) {
      final right = '${q['answer']}' == k;
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('$k.  ${q[k.toLowerCase()]}', style: TextStyle(fontWeight: right ? FontWeight.w800 : FontWeight.w500, color: right ? Colors.green.shade700 : cs.onSurface)),
      );
    }

    return _cbtCard(context, [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text('${q['text']}', style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3))),
        InkWell(onTap: () => _edit(q), child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.edit_outlined, color: cs.primary))),
        InkWell(onTap: () => _delete(q), child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.delete_outline, color: Colors.red.shade700))),
      ]),
      if ('${q['type']}' == 'typed')
        Padding(padding: const EdgeInsets.only(top: 4), child: Text('Typed answer: ${'${q['accept']}'.replaceAll('\n', ' | ')}', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.green.shade700)))
      else if ('${q['type']}' == 'num')
        Padding(padding: const EdgeInsets.only(top: 4), child: Text('Number: ${q['accept']} (margin ${q['margin']})', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.green.shade700)))
      else ...[
        if ('${q['a']}'.isNotEmpty) opt('A'),
        if ('${q['b']}'.isNotEmpty) opt('B'),
        if ('${q['c']}'.isNotEmpty) opt('C'),
        if ('${q['d']}'.isNotEmpty) opt('D'),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final need = _need;
    return Scaffold(
      body: Column(children: [
        _cbtHeader(context, 'Exam questions', _exam.isEmpty ? '' : '${_exam['title']}  |  ${_exam['class']}${('${_exam['record_label'] ?? ''}').isEmpty ? '' : '  |  Records to ${_exam['record_label']}'}', Icons.quiz),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                  if (_error != null) ErrorBox(_error!),
                  if (_exam.isNotEmpty) ...[
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final x in (_exam['subjects'] as List? ?? const []))
                        ChoiceChip(
                          label: Text('${(x as Map)['name']}  ${x['have']}/${x['q_count']}'),
                          selected: x['id'] == _subjectId,
                          onSelected: _busy
                              ? null
                              : (_) async {
                                  setState(() => _subjectId = (x['id'] as num).toInt());
                                  await _load();
                                },
                        ),
                    ]),
                    const SizedBox(height: 12),
                    _cbtCard(context, [
                      Row(children: [
                        Text('PROGRESS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
                        const Spacer(),
                        _cbtChip(_full ? 'Full' : 'Need ${need - _qs.length} more', _full ? Colors.green.shade700 : Colors.orange.shade800),
                      ]),
                      const SizedBox(height: 4),
                      Text('${_qs.length} / $need questions', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _full ? Colors.green.shade700 : cs.onSurface)),
                    ]),
                    if (!_full) ...[
                      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _busy ? null : _import, icon: const Icon(Icons.download, size: 18), label: const Text('Import from question bank'))),
                    ] else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
                        child: const Row(children: [Icon(Icons.check_circle, color: Colors.green), SizedBox(width: 10), Expanded(child: Text('This subject is complete. Delete a question to add another.'))]),
                      ),
                    if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
                    const SizedBox(height: 16),
                    Text('Exam questions', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurface)),
                    const SizedBox(height: 8),
                    if (_qs.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Center(child: Text('No questions yet.', style: TextStyle(color: cs.onSurfaceVariant)))),
                    ..._qs.map(_q),
                  ],
                ]),
        ),
      ]),
    );
  }
}

/// CBT schedule: exams of a term and class split into Unscheduled and Scheduled; tap one to set its window.
class CbtScheduleScreen extends ConsumerStatefulWidget {
  const CbtScheduleScreen({super.key});

  @override
  ConsumerState<CbtScheduleScreen> createState() => _CbtScheduleScreenState();
}

class _CbtScheduleScreenState extends ConsumerState<CbtScheduleScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _sessions = [], _terms = [], _exams = [], _classes = [];
  int? _sessionId, _termId, _classId;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'lessons/classes') as Map);
      _classes = _cbtList(d['classes']);
    } catch (_) {}
    await _load();
  }

  Future<void> _load({bool sessionChanged = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = <String, dynamic>{};
      if (_sessionId != null) q['session_id'] = _sessionId;
      if (sessionChanged) {
        q['term_id'] = 0;
      } else if (_termId != null) {
        q['term_id'] = _termId;
      }
      if (_classId != null) q['class_id'] = _classId;
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'cbt/exams', query: q) as Map);
      _sessions = _cbtList(d['sessions']);
      _terms = _cbtList(d['terms']);
      _exams = _cbtList(d['exams']);
      _sessionId = (d['session_id'] as num?)?.toInt();
      final t = (d['term_id'] as num?)?.toInt() ?? 0;
      _termId = t > 0 ? t : null;
      _exams.sort((a, b) => '${a['start_date']}'.compareTo('${b['start_date']}'));
    } catch (e) {
      _error = _cbtMsg(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _schedule(Map<String, dynamic> e) async {
    final m = await cbtPickSchedule(context, ref, e);
    if (m == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    _load();
  }

  Widget _row(Map<String, dynamic> e) {
    final cs = Theme.of(context).colorScheme;
    final sched = e['scheduled'] == true;
    return _cbtCard(context, onTap: () => _schedule(e), [
      Row(children: [
        Expanded(child: Text('${e['title']}', style: const TextStyle(fontWeight: FontWeight.w800))),
        Text('${e['question_count']}/${e['total_questions']} Qs', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
      ]),
      const SizedBox(height: 2),
      Text('${e['subject']}  |  ${e['class']}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
      const SizedBox(height: 6),
      Row(children: [
        Icon(sched ? Icons.event_available : Icons.event_busy, size: 16, color: sched ? Colors.green.shade700 : Colors.orange.shade800),
        const SizedBox(width: 6),
        Expanded(
          child: Text(sched ? '${_cbtWhen(e['start_date'])}  to  ${_cbtWhen(e['end_date'])}' : 'Tap to set the date and time',
              style: TextStyle(fontWeight: FontWeight.w600, color: sched ? cs.onSurface : Colors.orange.shade800)),
        ),
      ]),
    ]);
  }

  Widget _group(String title, List<Map<String, dynamic>> list) {
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 6, bottom: 8), child: Text('$title (${list.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
      ...list.map(_row),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final un = _exams.where((e) => e['scheduled'] != true).toList();
    final sc = _exams.where((e) => e['scheduled'] == true).toList();
    return Scaffold(
      body: Column(children: [
        _cbtHeader(context, 'CBT schedule', 'Exam dates, times and availability', Icons.event),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              Row(children: [
                Expanded(
                  child: PickField<int>(
                    value: _sessionId,
                    decoration: const InputDecoration(labelText: 'Session'),
                    items: [for (final s in _sessions) DropdownMenuItem<int>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
                    onChanged: (v) {
                      setState(() => _sessionId = v);
                      _load(sessionChanged: true);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PickField<int>(
                    value: _termId,
                    decoration: const InputDecoration(labelText: 'Term'),
                    onClear: () {
                      _termId = null;
                      _load();
                    },
                    items: [for (final t in _terms) DropdownMenuItem<int>(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
                    onChanged: (v) {
                      setState(() => _termId = v);
                      _load();
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              PickField<int>(
                value: _classId,
                decoration: const InputDecoration(labelText: 'Class'),
                onClear: () {
                  _classId = null;
                  _load();
                },
                items: [for (final c in _classes) DropdownMenuItem<int>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
                onChanged: (v) {
                  setState(() => _classId = v);
                  _load();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading)
                const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
              else if (_exams.isEmpty && _error == null)
                Padding(
                  padding: const EdgeInsets.all(30),
                  child: Center(child: Text('No exams found.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
                )
              else ...[
                _group('Unscheduled', un),
                _group('Scheduled', sc),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}
