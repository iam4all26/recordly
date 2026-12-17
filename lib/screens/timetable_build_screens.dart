import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Future<bool> _confirm(BuildContext context, String title, String body, String yes, {bool danger = false, IconData icon = Icons.help_outline}) =>
    rkConfirm(context, title: title, text: body, action: yes, icon: icon, danger: danger);

Widget _spin() => const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));

class _STPicker extends StatelessWidget {
  final List<Map<String, dynamic>> sessions, terms;
  final int? sid, tid;
  final void Function(int? sid, int? tid) onChanged;
  const _STPicker({required this.sessions, required this.terms, required this.sid, required this.tid, required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: PickCard<int>(
            label: 'Session',
            icon: Icons.calendar_month_outlined,
            value: sid,
            items: [for (final s in sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
            onChanged: (v) => onChanged(v, null),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PickCard<int>(
            label: 'Term',
            icon: Icons.layers_outlined,
            value: tid,
            items: [for (final s in terms) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
            onChanged: (v) => onChanged(sid, v),
          ),
        ),
      ]);
}

/// The "Build" tab: three entry points, shown by role.
class TimetableBuildTab extends ConsumerWidget {
  const TimetableBuildTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(appProvider).profile?.roles ?? const <String>[];
    final admin = roles.contains('admin') || roles.contains('super_admin');
    final canGen = admin || roles.contains('head_teacher');
    final canFreq = canGen || roles.contains('ict_officer');
    final canEdit = admin || roles.contains('ict_officer');
    final cs = Theme.of(context).colorScheme;
    var n = 0;
    Widget tile(IconData icon, String title, String sub, Widget screen) {
      final color = accentAt(n++);
      return RkCard(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)),
        child: Row(children: [
          RkTile(icon, color: color, size: 50),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text(sub, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ]),
          ),
          Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
        ]),
      );
    }

    return ListView(padding: const EdgeInsets.all(16), children: [
      const RkInfo('Build in this order: lessons per week for each subject, a teacher for every subject, then generate. Use Edit to adjust a class afterwards.', icon: Icons.route_outlined),
      const SizedBox(height: 14),
      if (canFreq) tile(Icons.format_list_numbered, 'Subject frequency', 'Lessons per week for each subject of a class', const SubjectFrequencyScreen()),
      if (canGen) tile(Icons.auto_awesome, 'Generate timetable', 'Place every lesson and remove teacher clashes', const TimetableGenerateScreen()),
      if (canEdit) tile(Icons.edit_calendar, 'Edit a class', 'Change individual lessons in one class', const TimetableEditScreen()),
    ]);
  }
}

// ------------------------------------------------------------------ Subject frequency

class SubjectFrequencyScreen extends ConsumerStatefulWidget {
  const SubjectFrequencyScreen({super.key});

  @override
  ConsumerState<SubjectFrequencyScreen> createState() => _SubjectFrequencyScreenState();
}

class _SubjectFrequencyScreenState extends ConsumerState<SubjectFrequencyScreen> {
  Map<String, dynamic> _d = {};
  int? _sid, _tid;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'timetable/frequency', query: {
        if (_sid != null) 'session_id': _sid,
        if (_tid != null) 'term_id': _tid,
      }) as Map);
      _sid = _i(_d['session_id']);
      _tid = _i(_d['term_id']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        const RkHeader('Subject frequency', subtitle: 'Lessons per week for each subject'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
              _STPicker(
                sessions: _maps(_d['sessions']),
                terms: _maps(_d['terms']),
                sid: _sid,
                tid: _tid,
                onChanged: (s, tt) {
                  _sid = s;
                  _tid = tt;
                  _load();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _error == null)
                for (var n = 0; n < _maps(_d['classes']).length; n++) ...[
                  Builder(builder: (_) {
                    final c = _maps(_d['classes'])[n];
                    final set = _i(c['weekly_lessons']) != 0;
                    return RkCard(
                      onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _FrequencyClassScreen(sid: _sid!, tid: _tid!, classId: _i(c['id']), className: '${c['name']}')));
                        _load();
                      },
                      child: Row(children: [
                        RkTile(Icons.class_outlined, color: accentAt(n)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${c['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                            const SizedBox(height: 4),
                            set
                                ? RkFact(Icons.menu_book_outlined, '${c['subjects_set']} subject(s), ${c['weekly_lessons']} lessons a week')
                                : RkPill('Not set yet', Colors.orange.shade700),
                          ]),
                        ),
                        Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                      ]),
                    );
                  }),
                ],
            ]),
          ),
        ),
      ]),
    );
  }
}

class _FrequencyClassScreen extends ConsumerStatefulWidget {
  final int sid, tid, classId;
  final String className;
  const _FrequencyClassScreen({required this.sid, required this.tid, required this.classId, required this.className});

  @override
  ConsumerState<_FrequencyClassScreen> createState() => _FrequencyClassScreenState();
}

class _FrequencyClassScreenState extends ConsumerState<_FrequencyClassScreen> {
  List<Map<String, dynamic>> _subjects = [];
  final Map<int, int> _freq = {};
  final Map<int, bool> _dbl = {};
  bool _loading = true, _saving = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'timetable/frequency', query: {'session_id': widget.sid, 'term_id': widget.tid, 'class_id': widget.classId}) as Map);
      _subjects = _maps(d['subjects']);
      for (final s in _subjects) {
        _freq[_i(s['id'])] = _i(s['frequency']);
        _dbl[_i(s['id'])] = s['is_double_period'] == true;
      }
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _ctrl.authed('POST', 'timetable/frequency/save', body: {
        'session_id': widget.sid,
        'term_id': widget.tid,
        'class_id': widget.classId,
        'subjects': [for (final s in _subjects) {'subject_id': _i(s['id']), 'frequency': _freq[_i(s['id'])] ?? 0, 'is_double_period': _dbl[_i(s['id'])] ?? false}],
      });
      if (mounted) {
        _say(context, 'Frequencies saved.');
        Navigator.of(context).pop();
      }
      return;
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _clear() async {
    if (!await _confirm(context, 'Clear all?', 'Remove every frequency for ${widget.className} this term?', 'Clear', danger: true, icon: Icons.delete_sweep_outlined)) return;
    try {
      await _ctrl.authed('POST', 'timetable/frequency/clear', body: {'session_id': widget.sid, 'term_id': widget.tid, 'class_id': widget.classId});
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not clear. Check your connection.');
    }
  }

  Widget _stepBtn(IconData icon, VoidCallback? onTap) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: onTap == null ? cs.outlineVariant.withValues(alpha: 0.3) : cs.primary.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(width: 38, height: 38, child: Icon(icon, color: onTap == null ? cs.outline : cs.primary)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _freq.values.fold<int>(0, (a, b) => a + b);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        RkHeader(
          widget.className,
          subtitle: 'Lessons per week for each subject',
          trailing: Material(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _clear,
              child: const SizedBox(width: 44, height: 44, child: Icon(Icons.delete_sweep_outlined, color: Colors.white)),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : ListView(padding: const EdgeInsets.all(16), children: [
                      const RkInfo('Set 0 to leave a subject out.', icon: Icons.info_outline),
                      const SizedBox(height: 14),
                      if (_subjects.isEmpty) const RkEmpty('This class has no subjects yet.', icon: Icons.menu_book_outlined),
                      for (var n = 0; n < _subjects.length; n++)
                        RkCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                          child: Row(children: [
                            RkTile(Icons.menu_book_outlined, color: accentAt(n), size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${_subjects[n]['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                Row(children: [
                                  Text('Double period', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                                  Switch(
                                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    value: _dbl[_i(_subjects[n]['id'])] ?? false,
                                    onChanged: (v) => setState(() => _dbl[_i(_subjects[n]['id'])] = v),
                                  ),
                                ]),
                              ]),
                            ),
                            _stepBtn(Icons.remove, (_freq[_i(_subjects[n]['id'])] ?? 0) > 0 ? () => setState(() => _freq[_i(_subjects[n]['id'])] = (_freq[_i(_subjects[n]['id'])] ?? 0) - 1) : null),
                            SizedBox(width: 34, child: Text('${_freq[_i(_subjects[n]['id'])] ?? 0}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
                            _stepBtn(Icons.add, (_freq[_i(_subjects[n]['id'])] ?? 0) < 20 ? () => setState(() => _freq[_i(_subjects[n]['id'])] = (_freq[_i(_subjects[n]['id'])] ?? 0) + 1) : null),
                          ]),
                        ),
                    ]),
        ),
        if (!_loading && _error == null)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(width: double.infinity, child: RkButton('Save ($total lessons a week)', icon: Icons.check, busy: _saving, onPressed: _save)),
            ),
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Generate

class TimetableGenerateScreen extends ConsumerStatefulWidget {
  const TimetableGenerateScreen({super.key});

  @override
  ConsumerState<TimetableGenerateScreen> createState() => _TimetableGenerateScreenState();
}

class _TimetableGenerateScreenState extends ConsumerState<TimetableGenerateScreen> {
  Map<String, dynamic> _d = {};
  int? _sid, _tid;
  bool _loading = true, _busy = false;
  String? _error, _result;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'timetable/generate', query: {
        if (_sid != null) 'session_id': _sid,
        if (_tid != null) 'term_id': _tid,
      }) as Map);
      _sid = _i(_d['session_id']);
      _tid = _i(_d['term_id']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _run(String path, String title, String body) async {
    if (!await _confirm(context, title, body, 'Continue')) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: {'session_id': _sid, 'term_id': _tid}) as Map);
      _result = '${d['message']}';
    } on ApiException catch (e) {
      _result = e.message;
    } catch (_) {
      _result = 'Could not complete. Check your connection and try again.';
    }
    if (mounted) setState(() => _busy = false);
    await _load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final issues = ((_d['issues'] as List?) ?? const []).map((e) => '$e').toList();
    final noTeacher = ((_d['subjects_without_teacher'] as List?) ?? const []).map((e) => '$e').toList();
    final single = ((_d['single_teacher_classes'] as List?) ?? const []).map((e) => '$e').toList();
    final existing = (_d['existing_lessons'] as num?)?.toInt() ?? 0;
    return Scaffold(
      body: Column(children: [
        const RkHeader('Generate timetable', subtitle: 'Place every lesson and avoid clashes'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
              _STPicker(
                sessions: _maps(_d['sessions']),
                terms: _maps(_d['terms']),
                sid: _sid,
                tid: _tid,
                onChanged: (s, tt) {
                  _sid = s;
                  _tid = tt;
                  _load();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _error == null) ...[
                if (_d['has_settings'] != true)
                  const ErrorBox('No timetable settings exist yet. Open the Settings tab and save them first.')
                else ...[
                  RkCard(
                    accent: issues.isEmpty ? Colors.green.shade600 : cs.error,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        RkTile(issues.isEmpty ? Icons.task_alt : Icons.rule, color: issues.isEmpty ? Colors.green.shade600 : cs.error, size: 40),
                        const SizedBox(width: 10),
                        Expanded(child: Text('Readiness', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                        RkPill(issues.isEmpty ? 'Ready' : '${issues.length} issue(s)', issues.isEmpty ? Colors.green.shade700 : cs.error),
                      ]),
                      const SizedBox(height: 8),
                      Text('${_d['slots_per_week']} lesson slots a week for each class, after breaks.', style: t.bodySmall),
                      if (_d['saved_for_this_term'] != true)
                        Text("These settings are the school's latest; none are saved for this term yet.", style: t.bodySmall),
                      const SizedBox(height: 6),
                      if (issues.isEmpty) Text('Every class fits within the available slots.', style: t.bodyMedium),
                      for (final i in issues) Text(i, style: t.bodySmall?.copyWith(color: cs.error)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 6, children: [
                        for (final l in _maps(_d['class_loads'])) RkPill('${l['class']}: ${l['lessons']}', cs.primary),
                      ]),
                    ]),
                  ),
                  if (_i(_d['subjects_without_teacher_count']) > 0)
                    RkCard(
                      accent: Colors.orange.shade600,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          RkTile(Icons.person_off_outlined, color: Colors.orange.shade700, size: 40),
                          const SizedBox(width: 10),
                          Expanded(child: Text('${_d['subjects_without_teacher_count']} subject(s) have no teacher', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                        ]),
                        const SizedBox(height: 6),
                        Text('Their lessons will be skipped. Assign teachers first under Assign teachers.', style: t.bodySmall),
                        const SizedBox(height: 6),
                        for (final n in noTeacher) Text(n, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      ]),
                    ),
                  if (_result != null) RkInfo(_result!, icon: Icons.info_outline),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run('timetable/generate', 'Generate timetable?', existing > 0 ? 'This replaces the current timetable ($existing lessons)${_d['protect_single'] == true ? ', except the protected single-teacher classes' : ''}. It can take up to a minute.' : 'This builds the timetable for every class. It can take up to a minute.'),
                    icon: _busy ? _spin() : const Icon(Icons.auto_awesome),
                    label: Text(_busy ? 'Working, please wait...' : 'Generate timetable'),
                  ),
                  if (single.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _run('timetable/generate-single', 'Generate single-teacher classes?', 'This rebuilds only ${single.join(', ')}.'),
                      icon: const Icon(Icons.person),
                      label: const Text('Generate single-teacher classes', maxLines: 1),
                    ),
                    const SizedBox(height: 8),
                    Text('Single-teacher classes: ${single.join(', ')}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ],
                ],
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Edit

class TimetableEditScreen extends ConsumerStatefulWidget {
  const TimetableEditScreen({super.key});

  @override
  ConsumerState<TimetableEditScreen> createState() => _TimetableEditScreenState();
}

class _TimetableEditScreenState extends ConsumerState<TimetableEditScreen> {
  Map<String, dynamic> _d = {};
  int? _sid, _tid, _classId;
  bool _loading = true, _saving = false;
  String? _error;
  // key "Day|period" -> {subject_id, teacher_id} pending edits (subject_id null = empty cell)
  final Map<String, Map<String, int?>> _pending = {};

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
      _pending.clear();
    });
    try {
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'timetable/edit', query: {
        if (_sid != null) 'session_id': _sid,
        if (_tid != null) 'term_id': _tid,
        if (_classId != null) 'class_id': _classId,
      }) as Map);
      _sid = _i(_d['session_id']);
      _tid = _i(_d['term_id']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _ctrl.authed('POST', 'timetable/edit', body: {
        'session_id': _sid,
        'term_id': _tid,
        'class_id': _classId,
        'changes': [
          for (final e in _pending.entries)
            {'day': e.key.split('|')[0], 'period': int.parse(e.key.split('|')[1]), 'subject_id': e.value['subject_id'], 'teacher_id': e.value['teacher_id']}
        ],
      });
      if (mounted) _say(context, 'Timetable updated.');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _editCell(String day, int period, Map<String, dynamic>? current) async {
    final key = '$day|$period';
    final pend = _pending[key];
    final subjects = _maps(_d['subjects']);
    final teachers = _maps(_d['teachers']);
    final assigned = Map<String, dynamic>.from((_d['assigned'] as Map?) ?? const {});
    int? sub = pend != null ? pend['subject_id'] : (current?['subject_id'] as num?)?.toInt();
    int? tea = pend != null ? pend['teacher_id'] : (current?['teacher_id'] as num?)?.toInt();
    final result = await showAppSheet<Map<String, int?>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            RkSheetTop(Icons.edit_calendar, '$day, period $period', subtitle: 'Choose the subject and teacher'),
            PickCard<int>(
              label: 'Subject',
              icon: Icons.menu_book_outlined,
              value: sub ?? 0,
              items: [
                const DropdownMenuItem(value: 0, child: Text('Empty (no lesson)')),
                for (final s in subjects) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}')),
              ],
              onChanged: (v) => setS(() {
                sub = (v == null || v == 0) ? null : v;
                if (sub != null && assigned['$sub'] != null) tea = _i(assigned['$sub']);
              }),
            ),
            const SizedBox(height: 12),
            PickCard<int>(
              label: 'Teacher',
              icon: Icons.person_outline,
              value: tea ?? 0,
              items: [
                const DropdownMenuItem(value: 0, child: Text('No teacher')),
                for (final t in teachers) DropdownMenuItem(value: _i(t['id']), child: Text('${t['name']}')),
              ],
              onChanged: (v) => setS(() => tea = (v == null || v == 0) ? null : v),
            ),
            const SizedBox(height: 20),
            RkButton('Apply', icon: Icons.check, onPressed: () => Navigator.pop(ctx, {'subject_id': sub, 'teacher_id': sub == null ? null : tea})),
          ]),
        ),
      ),
    );
    if (result != null && mounted) setState(() => _pending[key] = result);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final days = ((_d['days'] as List?) ?? const []).map((e) => '$e').toList();
    final ppd = (_d['periods_per_day'] as num?)?.toInt() ?? 8;
    final entries = {for (final e in _maps(_d['entries'])) '${e['day']}|${e['period']}': e};
    final subjects = {for (final s in _maps(_d['subjects'])) _i(s['id']): '${s['name']}'};
    final teachers = {for (final s in _maps(_d['teachers'])) _i(s['id']): '${s['name']}'};
    const w = 108.0, h = 62.0, dayW = 52.0;

    Widget box(Widget child, {double width = w, Color? color, VoidCallback? onTap}) => InkWell(
          onTap: onTap,
          child: Container(
            width: width,
            height: h,
            alignment: Alignment.center,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: color, border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5), width: 0.5)),
            child: child,
          ),
        );

    Widget cell(String day, int p) {
      final key = '$day|$p';
      final e = entries[key];
      final kind = e == null ? 'empty' : '${e['kind']}';
      if (kind == 'break' || kind == 'short_break') return box(Text('BREAK', style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.w800, fontSize: 11)));
      if (kind == 'activity') return box(Text('ACTIVITY', style: TextStyle(color: Colors.purple.shade700, fontWeight: FontWeight.w800, fontSize: 11)));
      if (kind == 'practical') return box(Text('${e?['subject'] ?? 'FIXED'}', style: TextStyle(color: Colors.blueGrey.shade700, fontWeight: FontWeight.w800, fontSize: 11), textAlign: TextAlign.center));
      final pend = _pending[key];
      final subId = pend != null ? pend['subject_id'] : (e?['subject_id'] as num?)?.toInt();
      final teaId = pend != null ? pend['teacher_id'] : (e?['teacher_id'] as num?)?.toInt();
      final changed = pend != null;
      return box(
        subId == null
            ? Text('+', style: TextStyle(color: cs.outline, fontSize: 18))
            : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(subjects[subId] ?? '${e?['subject'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                const SizedBox(height: 2),
                Text(teaId == null ? 'No teacher' : (teachers[teaId] ?? '${e?['teacher'] ?? ''}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
              ]),
        color: changed ? cs.primaryContainer.withValues(alpha: 0.5) : null,
        onTap: () => _editCell(day, p, e),
      );
    }

    return Scaffold(
      body: Column(children: [
        const RkHeader('Edit a class', subtitle: 'Change individual lessons'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
              _STPicker(
                sessions: _maps(_d['sessions']),
                terms: _maps(_d['terms']),
                sid: _sid,
                tid: _tid,
                onChanged: (s, tt) {
                  _sid = s;
                  _tid = tt;
                  _classId = null;
                  _load();
                },
              ),
              const SizedBox(height: 10),
              PickCard<int>(
                label: 'Class',
                icon: Icons.class_outlined,
                value: _classId,
                items: [for (final c in _maps(_d['classes'])) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
                onChanged: (v) {
                  _classId = v;
                  _load();
                },
              ),
              const SizedBox(height: 12),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _error == null && _classId == null) const RkEmpty('Choose a class to edit.', icon: Icons.edit_calendar),
              if (!_loading && _error == null && _classId != null) ...[
                const RkInfo('Tap a lesson cell to change it. Breaks, activities and fixed sessions are locked. Teachers can overlap here, so run Check timetable afterwards.', icon: Icons.touch_app_outlined),
                const SizedBox(height: 12),
                RkCard(
                  padding: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Column(children: [
                        Row(children: [
                          box(const SizedBox.shrink(), width: dayW),
                          for (var p = 1; p <= ppd; p++) box(Text('Period $p', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11)), color: cs.primary.withValues(alpha: 0.10)),
                        ]),
                        for (final d in days)
                          Row(children: [
                            box(Text(d.length > 3 ? d.substring(0, 3) : d, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)), width: dayW, color: cs.primary.withValues(alpha: 0.10)),
                            for (var p = 1; p <= ppd; p++) cell(d, p),
                          ]),
                      ]),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
        if (_pending.isNotEmpty)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(children: [
                TextButton(onPressed: _saving ? null : () => setState(_pending.clear), child: const Text('Discard')),
                const SizedBox(width: 8),
                Expanded(child: RkButton('Save ${_pending.length} change(s)', icon: Icons.check, busy: _saving, onPressed: _save)),
              ]),
            ),
          ),
      ]),
    );
  }
}
