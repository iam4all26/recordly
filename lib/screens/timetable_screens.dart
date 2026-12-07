import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'timetable_build_screens.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

const _allDays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

/// Timetable: view for everyone on staff, the clash check for admin, settings for admin and ICT officer.
class TimetableScreen extends ConsumerWidget {
  const TimetableScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(appProvider).profile?.roles ?? const <String>[];
    final admin = roles.contains('admin') || roles.contains('super_admin');
    final settings = admin || roles.contains('ict_officer');
    final canBuild = admin || roles.contains('head_teacher') || roles.contains('ict_officer');
    final tabs = <String, Widget>{
      'View': const _ViewTab(),
      if (canBuild) 'Build': const TimetableBuildTab(),
      if (admin) 'Check': const _CheckTab(),
      if (settings) 'Settings': const _SettingsTab(),
    };
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Timetable'),
          bottom: tabs.length > 1 ? TabBar(tabs: [for (final k in tabs.keys) Tab(text: k)]) : null,
        ),
        body: TabBarView(children: tabs.values.toList()),
      ),
    );
  }
}

/// One part of the timetable on its own screen, reached from its own card in the Classes and timetable hub.
class _TimetableSection extends StatelessWidget {
  final String title;
  final Widget body;
  const _TimetableSection(this.title, this.body);
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(title)), body: body);
}

class TimetableViewScreen extends StatelessWidget {
  const TimetableViewScreen({super.key});
  @override
  Widget build(BuildContext context) => const _TimetableSection('View timetable', _ViewTab());
}

class TimetableBuildScreen extends StatelessWidget {
  const TimetableBuildScreen({super.key});
  @override
  Widget build(BuildContext context) => const _TimetableSection('Build timetable', TimetableBuildTab());
}

class TimetableCheckScreen extends StatelessWidget {
  const TimetableCheckScreen({super.key});
  @override
  Widget build(BuildContext context) => const _TimetableSection('Check timetable', _CheckTab());
}

class TimetableSettingsScreen extends StatelessWidget {
  const TimetableSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => const _TimetableSection('Timetable settings', _SettingsTab());
}

// ------------------------------------------------------------------ shared pickers

class _SessionTermPicker extends StatelessWidget {
  final List<Map<String, dynamic>> sessions, terms;
  final int? sid, tid;
  final void Function(int? sid, int? tid) onChanged;
  const _SessionTermPicker({required this.sessions, required this.terms, required this.sid, required this.tid, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      PickField<int>(
        value: sid,
        decoration: const InputDecoration(labelText: 'Session'),
        items: [for (final s in sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
        onChanged: (v) => onChanged(v, null),
      ),
      const SizedBox(height: 10),
      PickField<int>(
        value: tid,
        decoration: const InputDecoration(labelText: 'Term'),
        items: [for (final s in terms) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
        onChanged: (v) => onChanged(sid, v),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ View

class _ViewTab extends ConsumerStatefulWidget {
  const _ViewTab();

  @override
  ConsumerState<_ViewTab> createState() => _ViewTabState();
}

class _ViewTabState extends ConsumerState<_ViewTab> {
  Map<String, dynamic> _d = {};
  int? _sid, _tid, _classId, _teacherId;
  bool _loading = true;
  String? _error;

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
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'timetable', query: {
        if (_sid != null) 'session_id': _sid,
        if (_tid != null) 'term_id': _tid,
        if (_classId != null) 'class_id': _classId,
        if (_teacherId != null) 'teacher_id': _teacherId,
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

  bool _saving = false;

  Future<void> _savePdf() async {
    setState(() => _saving = true);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'timetable/pdf', query: {
        if (_sid != null) 'session_id': _sid,
        if (_tid != null) 'term_id': _tid,
        if (_classId != null) 'class_id': _classId,
        if (_teacherId != null) 'teacher_id': _teacherId,
      }) as Map);
      final saved = await saveDownload(
        dialogTitle: 'Save timetable',
        fileName: '${d['filename']}',
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The timetable could not be saved.';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) _say(context, err);
  }

  @override
  Widget build(BuildContext context) {
    final teacherMode = _d['mode'] == 'teacher';
    final days = ((_d['days'] as List?) ?? const []).map((e) => '$e').toList();
    final ppd = (_d['periods_per_day'] as num?)?.toInt() ?? 8;
    final timings = Map<String, dynamic>.from((_d['timings'] as Map?) ?? const {});
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        _SessionTermPicker(
          sessions: _maps(_d['sessions']),
          terms: _maps(_d['terms']),
          sid: _sid,
          tid: _tid,
          onChanged: (s, t) {
            _sid = s;
            _tid = t;
            _load();
          },
        ),
        const SizedBox(height: 10),
        PickField<int>(
          value: _teacherId ?? 0,
          decoration: const InputDecoration(labelText: 'Teacher'),
          items: [
            const DropdownMenuItem(value: 0, child: Text('All classes (master view)')),
            for (final t in _maps(_d['teachers'])) DropdownMenuItem(value: _i(t['id']), child: Text('${t['name']}')),
          ],
          onChanged: (v) {
            _teacherId = (v == null || v == 0) ? null : v;
            if (_teacherId != null) _classId = null;
            _load();
          },
        ),
        if (!teacherMode) ...[
          const SizedBox(height: 10),
          PickField<int>(
            value: _classId ?? 0,
            decoration: const InputDecoration(labelText: 'Class'),
            items: [
              const DropdownMenuItem(value: 0, child: Text('All classes')),
              for (final c in _maps(_d['classes'])) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}')),
            ],
            onChanged: (v) {
              _classId = (v == null || v == 0) ? null : v;
              _load();
            },
          ),
        ],
        const SizedBox(height: 12),
        if (!_loading && _error == null && (teacherMode || _maps(_d['timetables']).isNotEmpty))
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: _saving ? null : _savePdf,
              icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Save as PDF'),
            ),
          ),
        if (_error != null) ErrorBox(_error!),
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _error == null) ...[
          if (teacherMode)
            _GridCard(title: 'Personal schedule', days: days, ppd: ppd, timings: timings, entries: _maps(_d['entries']), teacher: true)
          else if (_maps(_d['timetables']).isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No timetable found for this term.')))
          else
            for (final t in _maps(_d['timetables']))
              _GridCard(title: '${t['name']}', days: days, ppd: ppd, timings: const {}, entries: _maps(t['entries']), teacher: false),
        ],
      ]),
    );
  }
}

class _GridCard extends StatelessWidget {
  final String title;
  final List<String> days;
  final int ppd;
  final Map<String, dynamic> timings;
  final List<Map<String, dynamic>> entries;
  final bool teacher;
  const _GridCard({required this.title, required this.days, required this.ppd, required this.timings, required this.entries, required this.teacher});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final cell = <String, Map<String, dynamic>>{for (final e in entries) '${e['day']}|${e['period']}': e};
    const w = 108.0, h = 62.0, dayW = 52.0;

    Widget content(Map<String, dynamic>? e) {
      if (e == null) return Center(child: Text('-', style: TextStyle(color: cs.outline)));
      switch ('${e['kind']}') {
        case 'break':
          return Center(child: Text('BREAK', style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.w800, fontSize: 11)));
        case 'short_break':
          return Center(child: Text('SHORT\nBREAK', textAlign: TextAlign.center, style: TextStyle(color: Colors.orange.shade800, fontWeight: FontWeight.w800, fontSize: 10)));
        case 'activity':
          return Center(child: Text('ACTIVITY', style: TextStyle(color: Colors.purple.shade700, fontWeight: FontWeight.w800, fontSize: 11)));
        default:
          final sub = '${e['subject'] ?? 'Practical'}';
          final sec = teacher ? '${e['class'] ?? ''}' : '${e['teacher'] ?? 'No teacher'}';
          return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            const SizedBox(height: 2),
            Text(sec, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
          ]);
      }
    }

    Widget box(Widget child, {double width = w, Color? color}) => Container(
          width: width,
          height: h,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: color, border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5), width: 0.5)),
          child: child,
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(children: [
              Row(children: [
                box(const SizedBox.shrink(), width: dayW),
                for (var p = 1; p <= ppd; p++)
                  box(Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('Period $p', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11)),
                    if (timings['$p'] != null) Text('${timings['$p']}', style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant)),
                  ]), color: cs.surfaceContainerHighest.withValues(alpha: 0.4)),
              ]),
              for (final d in days)
                Row(children: [
                  box(Text(d.length > 3 ? d.substring(0, 3) : d, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)), width: dayW, color: cs.surfaceContainerHighest.withValues(alpha: 0.4)),
                  for (var p = 1; p <= ppd; p++) box(content(cell['$d|$p'])),
                ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Check

class _CheckTab extends ConsumerStatefulWidget {
  const _CheckTab();

  @override
  ConsumerState<_CheckTab> createState() => _CheckTabState();
}

class _CheckTabState extends ConsumerState<_CheckTab> {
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
      _d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'timetable/check', query: {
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

  Widget _section(String title, List<Map<String, dynamic>> rows, String Function(Map<String, dynamic>) line) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$title (${rows.length})', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          for (final r in rows) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(line(r), style: Theme.of(context).textTheme.bodySmall)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final score = (_d['score'] as num?)?.toDouble() ?? 100;
    final counts = Map<String, dynamic>.from((_d['counts'] as Map?) ?? const {});
    final clean = (counts['shortfalls'] ?? 0) == 0 && (counts['teacher_clashes'] ?? 0) == 0 && (counts['class_clashes'] ?? 0) == 0;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        _SessionTermPicker(
          sessions: _maps(_d['sessions']),
          terms: _maps(_d['terms']),
          sid: _sid,
          tid: _tid,
          onChanged: (s, t) {
            _sid = s;
            _tid = t;
            _load();
          },
        ),
        const SizedBox(height: 12),
        if (_error != null) ErrorBox(_error!),
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _error == null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Text('${score.toStringAsFixed(score == score.roundToDouble() ? 0 : 1)}%',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: score >= 100 ? Colors.green.shade700 : (score > 80 ? Colors.orange.shade800 : Colors.red.shade700))),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Health score of ${_d['required_lessons']} required lessons.\n${counts['shortfalls']} shortfall(s), ${counts['teacher_clashes']} teacher clash(es), ${counts['class_clashes']} class double-booking(s).',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ]),
            ),
          ),
          if (clean) const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('Nothing to fix. Combined classes sharing a fixed session are ignored.'))),
          _section('Lessons not placed', _maps(_d['shortfalls']), (r) => '${r['class']} - ${r['subject']}: ${r['actual']} of ${r['required']} placed (${r['missing']} missing)'),
          _section('Teacher clashes', _maps(_d['teacher_clashes']), (r) => '${r['teacher']} on ${r['day']} period ${r['period']}: ${r['classes']}'),
          _section('Class double-bookings', _maps(_d['class_clashes']), (r) => '${r['class']} on ${r['day']} period ${r['period']} has ${r['count']} lessons'),
        ],
      ]),
    );
  }
}

// ------------------------------------------------------------------ Settings

class _SettingsTab extends ConsumerStatefulWidget {
  const _SettingsTab();

  @override
  ConsumerState<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends ConsumerState<_SettingsTab> {
  Map<String, dynamic> _d = {};
  int? _sid, _tid;
  bool _loading = true, _saving = false, _saved = true;
  String? _error;

  Set<String> _days = {}, _actDays = {};
  Set<int> _single = {}, _actClasses = {};
  bool _short = false, _excl = false;
  final _ppd = TextEditingController();
  final _breakAfter = TextEditingController();
  final _breakDur = TextEditingController();
  final _shortAfter = TextEditingController();
  final _shortDur = TextEditingController();
  final _actPeriods = TextEditingController();
  Map<int, List<String>> _timings = {};

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_ppd, _breakAfter, _breakDur, _shortAfter, _shortDur, _actPeriods]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'timetable/config', query: {
        if (_sid != null) 'session_id': _sid,
        if (_tid != null) 'term_id': _tid,
      }) as Map);
      _sid = _i(_d['session_id']);
      _tid = _i(_d['term_id']);
      _saved = _d['saved_for_this_term'] == true;
      final c = Map<String, dynamic>.from(_d['config'] as Map);
      _days = ((c['days'] as List).map((e) => '$e')).toSet();
      _actDays = ((c['activity_days'] as List).map((e) => '$e')).toSet();
      _single = ((c['single_teacher_class_ids'] as List).map((e) => _i(e))).toSet();
      _actClasses = ((c['activity_class_ids'] as List).map((e) => _i(e))).toSet();
      _short = c['include_short_break'] == true;
      _excl = c['exclude_single_teachers'] == true;
      _ppd.text = '${c['periods_per_day']}';
      _breakAfter.text = '${c['break_after_period']}';
      _breakDur.text = '${c['break_duration']}';
      _shortAfter.text = '${c['short_break_after_period']}';
      _shortDur.text = '${c['short_break_duration']}';
      _actPeriods.text = '${c['activity_periods']}';
      final tm = Map<String, dynamic>.from(_d['timings'] as Map);
      _timings = {for (final e in tm.entries) int.parse(e.key): [(e.value as Map)['start'] as String, (e.value as Map)['end'] as String]};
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
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'timetable/config', body: {
        'session_id': _sid,
        'term_id': _tid,
        'days': _allDays.where(_days.contains).toList(),
        'periods_per_day': int.tryParse(_ppd.text) ?? 0,
        'break_after_period': int.tryParse(_breakAfter.text) ?? 0,
        'break_duration': int.tryParse(_breakDur.text) ?? 0,
        'include_short_break': _short,
        'short_break_after_period': int.tryParse(_shortAfter.text) ?? 0,
        'short_break_duration': int.tryParse(_shortDur.text) ?? 0,
        'activity_periods': _actPeriods.text.trim(),
        'activity_days': _allDays.where(_actDays.contains).toList(),
        'activity_class_ids': _actClasses.toList(),
        'single_teacher_class_ids': _single.toList(),
        'exclude_single_teachers': _excl,
        'timings': {for (final e in _timings.entries) '${e.key}': {'start': e.value[0], 'end': e.value[1]}},
      }) as Map);
      if (mounted) _say(context, '${d['message']}');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
    if (mounted) setState(() => _saving = false);
  }

  String _hm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  TimeOfDay _parse(String s) {
    final p = s.split(':');
    return TimeOfDay(hour: int.tryParse(p[0]) ?? 8, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
  }

  Future<void> _timingsSheet() async {
    final n = int.tryParse(_ppd.text) ?? 0;
    if (n < 1 || n > 15) {
      _say(context, 'Enter the number of periods first (1 to 15).');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.8,
          builder: (_, scroll) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Period times', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(controller: scroll, children: [
                  for (var p = 1; p <= n; p++)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Period $p'),
                      subtitle: Row(children: [
                        for (var k = 0; k < 2; k++) ...[
                          if (k == 1) const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('to')),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(96, 40)),
                            onPressed: () async {
                              final cur = _timings[p] ?? ['08:00', '08:40'];
                              final t = await showTimePicker(context: ctx, initialTime: _parse(cur[k]));
                              if (t != null) {
                                final next = [...cur];
                                next[k] = _hm(t);
                                setS(() => _timings[p] = next);
                              }
                            },
                            child: Text(_timings[p]?[k] ?? '--:--'),
                          ),
                        ],
                      ]),
                    ),
                ]),
              ),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
            ]),
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _addPractical() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PracticalSheet(tid: _tid!, teachers: _maps(_d['teachers']), classes: _maps(_d['classes'])),
    );
    if (done == true) _load();
  }

  Future<void> _delPractical(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete fixed session?'),
        content: Text('Remove "${p['name']}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _ctrl.authed('POST', 'timetable/practical/delete', body: {'id': _i(p['id'])});
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not delete. Check your connection.');
    }
  }

  Widget _num(TextEditingController c, String label) => TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label));

  Widget _classChips(Set<int> set) => Wrap(spacing: 6, runSpacing: 0, children: [
        for (final c in _maps(_d['classes']))
          FilterChip(
            label: Text('${c['name']}'),
            selected: set.contains(_i(c['id'])),
            onSelected: (v) => setState(() => v ? set.add(_i(c['id'])) : set.remove(_i(c['id']))),
          ),
      ]);

  Widget _dayChips(Set<String> set) => Wrap(spacing: 6, runSpacing: 0, children: [
        for (final d in _allDays) FilterChip(label: Text(d), selected: set.contains(d), onSelected: (v) => setState(() => v ? set.add(d) : set.remove(d))),
      ]);

  Widget _head(String t) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 6), child: Text(t, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
        _SessionTermPicker(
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
        const SizedBox(height: 8),
        if (_error != null) ErrorBox(_error!),
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _error == null) ...[
          if (!_saved) Text('No settings saved for this term yet. These are the school\'s latest settings; save to keep them for this term.', style: t.bodySmall),
          _head('School days'),
          _dayChips(_days),
          _head('Periods'),
          _num(_ppd, 'Periods per day (1 to 15)'),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _timingsSheet, icon: const Icon(Icons.schedule), label: Text(_timings.isEmpty ? 'Set period times' : 'Edit period times (${_timings.length} set)')),
          _head('Long break'),
          Row(children: [Expanded(child: _num(_breakAfter, 'After period')), const SizedBox(width: 10), Expanded(child: _num(_breakDur, 'Minutes'))]),
          _head('Short break'),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Include a short break'), value: _short, onChanged: (v) => setState(() => _short = v)),
          if (_short) Row(children: [Expanded(child: _num(_shortAfter, 'After period')), const SizedBox(width: 10), Expanded(child: _num(_shortDur, 'Minutes'))]),
          _head('Single-teacher classes'),
          Text('Classes such as Nursery that have one teacher all day. They can be generated separately.', style: t.bodySmall),
          const SizedBox(height: 6),
          _classChips(_single),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Use single-class generator for these classes'), value: _excl, onChanged: (v) => setState(() => _excl = v)),
          _head('Activities (assembly, sports)'),
          TextField(controller: _actPeriods, decoration: const InputDecoration(labelText: 'Periods', hintText: 'e.g. 1 or 7,8')),
          const SizedBox(height: 8),
          Text('Active days', style: t.labelLarge),
          _dayChips(_actDays),
          const SizedBox(height: 8),
          Text('Classes taking part (none selected means the whole school)', style: t.labelLarge),
          _classChips(_actClasses),
          const SizedBox(height: 16),
          FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save settings')),
          _head('Fixed sessions for this term'),
          if (_maps(_d['practicals']).isEmpty) Text('No fixed sessions added.', style: t.bodySmall),
          for (final p in _maps(_d['practicals']))
            Card(
              child: ListTile(
                title: Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${p['day']}, period ${p['periods']}  ·  ${p['teacher']}\n${p['classes'] ?? ''}'),
                isThreeLine: true,
                trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _delPractical(p)),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _addPractical, icon: const Icon(Icons.add), label: const Text('Add fixed session')),
        ],
      ]),
    );
  }
}

class _PracticalSheet extends ConsumerStatefulWidget {
  final int tid;
  final List<Map<String, dynamic>> teachers, classes;
  const _PracticalSheet({required this.tid, required this.teachers, required this.classes});

  @override
  ConsumerState<_PracticalSheet> createState() => _PracticalSheetState();
}

class _PracticalSheetState extends ConsumerState<_PracticalSheet> {
  final _name = TextEditingController();
  final _periods = TextEditingController();
  String? _day;
  int? _teacher;
  final Set<int> _classes = {};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _periods.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'timetable/practical', body: {
        'term_id': widget.tid,
        'name': _name.text.trim(),
        'day': _day,
        'periods': _periods.text.trim(),
        'teacher_id': _teacher,
        'class_ids': _classes.toList(),
      });
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Add fixed session', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('A lesson that always sits at the same time, such as a practical or a combined class.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Computer practical')),
          const SizedBox(height: 10),
          PickField<String>(
            value: _day,
            decoration: const InputDecoration(labelText: 'Day'),
            items: [for (final d in _allDays) DropdownMenuItem(value: d, child: Text(d))],
            onChanged: (v) => setState(() => _day = v),
          ),
          const SizedBox(height: 10),
          TextField(controller: _periods, decoration: const InputDecoration(labelText: 'Periods', hintText: 'e.g. 3 or 3,4')),
          const SizedBox(height: 10),
          PickField<int>(
            value: _teacher,
            decoration: const InputDecoration(labelText: 'Teacher'),
            items: [for (final t in widget.teachers) DropdownMenuItem(value: _i(t['id']), child: Text('${t['name']}'))],
            onChanged: (v) => setState(() => _teacher = v),
          ),
          const SizedBox(height: 10),
          Text('Classes', style: Theme.of(context).textTheme.labelLarge),
          Wrap(spacing: 6, runSpacing: 0, children: [
            for (final c in widget.classes)
              FilterChip(label: Text('${c['name']}'), selected: _classes.contains(_i(c['id'])), onSelected: (v) => setState(() => v ? _classes.add(_i(c['id'])) : _classes.remove(_i(c['id'])))),
          ]),
          if (_error != null) ...[const SizedBox(height: 8), ErrorBox(_error!)],
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _save, child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Add')),
        ]),
      ),
    );
  }
}
