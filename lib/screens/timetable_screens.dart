import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'timetable_build_screens.dart';
import 'rk_kit.dart';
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
      child: Builder(builder: (ctx) {
        final c = DefaultTabController.of(ctx);
        return Scaffold(
          body: Column(children: [
            const RkHeader('Timetable', subtitle: 'Lessons, clashes and settings'),
            if (tabs.length > 1)
              AnimatedBuilder(
                animation: c,
                builder: (_, __) => RkPillTabs(labels: tabs.keys.toList(), index: c.index, onChanged: c.animateTo),
              ),
            Expanded(child: TabBarView(children: tabs.values.toList())),
          ]),
        );
      }),
    );
  }
}

/// One part of the timetable on its own screen, reached from its own card in the Classes and timetable hub.
class _TimetableSection extends StatelessWidget {
  final String title;
  final Widget body;
  const _TimetableSection(this.title, this.body);
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          RkHeader(title, subtitle: _subtitleFor(title)),
          Expanded(child: body),
        ]),
      );

  static String _subtitleFor(String t) {
    switch (t) {
      case 'View timetable':
        return 'See the school timetable';
      case 'Build timetable':
        return 'Set up the lessons of the timetable';
      case 'Check timetable':
        return 'Clashes, shortfalls and a health score';
      default:
        return 'Periods, days and breaks';
    }
  }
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
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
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
        PickCard<int>(
          label: 'Teacher',
          icon: Icons.person_outline,
          value: _teacherId ?? 0,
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
          PickCard<int>(
            label: 'Class',
            icon: Icons.class_outlined,
            value: _classId ?? 0,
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
              label: const Text('Save as PDF', maxLines: 1),
            ),
          ),
        if (_error != null) ErrorBox(_error!),
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _error == null) ...[
          if (teacherMode)
            _GridCard(title: 'Personal schedule', days: days, ppd: ppd, timings: timings, entries: _maps(_d['entries']), teacher: true)
          else if (_maps(_d['timetables']).isEmpty)
            const RkEmpty('No timetable found for this term.', icon: Icons.table_chart_outlined)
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

    Color? tint(Map<String, dynamic>? e) {
      if (e == null) return null;
      switch ('${e['kind']}') {
        case 'break':
          return Colors.green.withValues(alpha: 0.10);
        case 'short_break':
          return Colors.orange.withValues(alpha: 0.10);
        case 'activity':
          return Colors.purple.withValues(alpha: 0.10);
        default:
          return cs.primary.withValues(alpha: 0.07);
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

    return RkCard(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            RkTile(teacher ? Icons.person_pin_outlined : Icons.class_outlined, size: 38),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(children: [
              Row(children: [
                box(const SizedBox.shrink(), width: dayW),
                for (var p = 1; p <= ppd; p++)
                  box(Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('Period $p', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11)),
                    if (timings['$p'] != null) Text('${timings['$p']}', style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant)),
                  ]), color: cs.primary.withValues(alpha: 0.10)),
              ]),
              for (final d in days)
                Row(children: [
                  box(Text(d.length > 3 ? d.substring(0, 3) : d, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)), width: dayW, color: cs.primary.withValues(alpha: 0.10)),
                  for (var p = 1; p <= ppd; p++) box(content(cell['$d|$p']), color: tint(cell['$d|$p'])),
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

  Widget _section(String title, IconData icon, Color color, List<Map<String, dynamic>> rows, String Function(Map<String, dynamic>) line) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return RkCard(
      accent: color,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          RkTile(icon, color: color, size: 38),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
          RkPill('${rows.length}', color),
        ]),
        const SizedBox(height: 8),
        for (final r in rows)
          Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(line(r), style: t.bodySmall?.copyWith(color: cs.onSurface))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final score = (_d['score'] as num?)?.toDouble() ?? 100;
    final counts = Map<String, dynamic>.from((_d['counts'] as Map?) ?? const {});
    final clean = (counts['shortfalls'] ?? 0) == 0 && (counts['teacher_clashes'] ?? 0) == 0 && (counts['class_clashes'] ?? 0) == 0;
    final sc = score >= 100 ? Colors.green.shade700 : (score > 80 ? Colors.orange.shade800 : Colors.red.shade700);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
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
        const SizedBox(height: 14),
        if (_error != null) ErrorBox(_error!),
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _error == null) ...[
          RkCard(
            accent: sc,
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              SizedBox(
                width: 74,
                height: 74,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: (score.clamp(0, 100)) / 100,
                      strokeWidth: 7,
                      color: sc,
                      backgroundColor: cs.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  Text('${score.toStringAsFixed(score == score.roundToDouble() ? 0 : 1)}%',
                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: sc)),
                ]),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Health score', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    'Of ${_d['required_lessons']} required lessons.\n${counts['shortfalls']} shortfall(s), ${counts['teacher_clashes']} teacher clash(es), ${counts['class_clashes']} class double-booking(s).',
                    style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ]),
              ),
            ]),
          ),
          if (clean) const RkInfo('Nothing to fix. Combined classes sharing a fixed session are ignored.', icon: Icons.check_circle_outline, color: Color(0xFF12A150)),
          _section('Lessons not placed', Icons.event_busy_outlined, Colors.orange.shade700, _maps(_d['shortfalls']),
              (r) => '${r['class']} - ${r['subject']}: ${r['actual']} of ${r['required']} placed (${r['missing']} missing)'),
          _section('Teacher clashes', Icons.person_off_outlined, Colors.red.shade600, _maps(_d['teacher_clashes']),
              (r) => '${r['teacher']} on ${r['day']} period ${r['period']}: ${r['classes']}'),
          _section('Class double-bookings', Icons.layers_clear_outlined, Colors.red.shade600, _maps(_d['class_clashes']),
              (r) => '${r['class']} on ${r['day']} period ${r['period']} has ${r['count']} lessons'),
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
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          builder: (_, scroll) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const RkSheetTop(Icons.schedule, 'Period times', subtitle: 'When each period starts and ends'),
              Expanded(
                child: ListView(controller: scroll, children: [
                  for (var p = 1; p <= n; p++)
                    RkCard(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                      child: Row(children: [
                        Expanded(child: Text('Period $p', style: const TextStyle(fontWeight: FontWeight.w800))),
                        for (var k = 0; k < 2; k++) ...[
                          if (k == 1) const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('to')),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(84, 40), padding: const EdgeInsets.symmetric(horizontal: 10)),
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
              RkButton('Done', icon: Icons.check, onPressed: () => Navigator.pop(ctx)),
            ]),
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _addPractical() async {
    final done = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PracticalSheet(tid: _tid!, teachers: _maps(_d['teachers']), classes: _maps(_d['classes'])),
    );
    if (done == true) _load();
  }

  Future<void> _delPractical(Map<String, dynamic> p) async {
    final ok = await rkConfirm(context,
        title: 'Delete fixed session?', text: 'Remove "${p['name']}"? This cannot be undone.', action: 'Delete', icon: Icons.delete_outline, danger: true);
    if (!ok) return;
    try {
      await _ctrl.authed('POST', 'timetable/practical/delete', body: {'id': _i(p['id'])});
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not delete. Check your connection.');
    }
  }

  Widget _num(TextEditingController c, String label) => TextField(controller: c, keyboardType: TextInputType.number, decoration: rkDeco(context, label, Icons.timer_outlined));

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

  Widget _head(String t) => Padding(padding: const EdgeInsets.only(top: 10), child: RkSection(t));

  Widget _group(List<Widget> children) => RkCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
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
        const SizedBox(height: 10),
        if (_error != null) ErrorBox(_error!),
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _error == null) ...[
          if (!_saved) ...[
            const RkInfo("No settings saved for this term yet. These are the school's latest settings; save to keep them for this term.", icon: Icons.info_outline),
            const SizedBox(height: 4),
          ],
          _head('School days'),
          _group([_dayChips(_days)]),
          _head('Periods'),
          _group([
            _num(_ppd, 'Periods per day (1 to 15)'),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _timingsSheet,
              icon: const Icon(Icons.schedule),
              label: Text(_timings.isEmpty ? 'Set period times' : 'Edit period times (${_timings.length} set)', maxLines: 1),
            ),
          ]),
          _head('Breaks'),
          _group([
            Text('Long break', style: t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(children: [Expanded(child: _num(_breakAfter, 'After period')), const SizedBox(width: 10), Expanded(child: _num(_breakDur, 'Minutes'))]),
            const SizedBox(height: 6),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Include a short break', style: TextStyle(fontWeight: FontWeight.w700)), value: _short, onChanged: (v) => setState(() => _short = v)),
            if (_short) Row(children: [Expanded(child: _num(_shortAfter, 'After period')), const SizedBox(width: 10), Expanded(child: _num(_shortDur, 'Minutes'))]),
          ]),
          _head('Single-teacher classes'),
          _group([
            Text('Classes such as Nursery that have one teacher all day. They can be generated separately.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            _classChips(_single),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Use single-class generator for these classes'), value: _excl, onChanged: (v) => setState(() => _excl = v)),
          ]),
          _head('Activities (assembly, sports)'),
          _group([
            TextField(controller: _actPeriods, decoration: rkDeco(context, 'Periods', Icons.sports_outlined, hint: 'e.g. 1 or 7,8')),
            const SizedBox(height: 10),
            Text('Active days', style: t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            _dayChips(_actDays),
            const SizedBox(height: 10),
            Text('Classes taking part (none selected means the whole school)', style: t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            _classChips(_actClasses),
          ]),
          RkButton('Save settings', icon: Icons.check, busy: _saving, onPressed: _save),
          const SizedBox(height: 8),
          _head('Fixed sessions for this term'),
          if (_maps(_d['practicals']).isEmpty) const RkEmpty('No fixed sessions added.', icon: Icons.push_pin_outlined),
          for (final p in _maps(_d['practicals']))
            RkCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
              child: Row(children: [
                const RkTile(Icons.push_pin_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 14, runSpacing: 4, children: [
                      RkFact(Icons.event_outlined, '${p['day']}, period ${p['periods']}'),
                      RkFact(Icons.person_outline, '${p['teacher']}'),
                    ]),
                    if (('${p['classes'] ?? ''}').isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: 4), child: RkFact(Icons.class_outlined, '${p['classes']}')),
                  ]),
                ),
                IconButton(icon: Icon(Icons.delete_outline, color: cs.error), onPressed: () => _delPractical(p)),
              ]),
            ),
          const SizedBox(height: 4),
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
      padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const RkSheetTop(Icons.push_pin_outlined, 'Add fixed session', subtitle: 'A lesson that always sits at the same time, such as a practical or a combined class.'),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: rkDeco(context, 'Name', Icons.edit_outlined, hint: 'e.g. Computer practical')),
          const SizedBox(height: 12),
          PickCard<String>(
            label: 'Day',
            icon: Icons.event_outlined,
            value: _day,
            items: [for (final d in _allDays) DropdownMenuItem(value: d, child: Text(d))],
            onChanged: (v) => setState(() => _day = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: _periods, decoration: rkDeco(context, 'Periods', Icons.timer_outlined, hint: 'e.g. 3 or 3,4')),
          const SizedBox(height: 12),
          PickCard<int>(
            label: 'Teacher',
            icon: Icons.person_outline,
            value: _teacher,
            items: [for (final t in widget.teachers) DropdownMenuItem(value: _i(t['id']), child: Text('${t['name']}'))],
            onChanged: (v) => setState(() => _teacher = v),
          ),
          const SizedBox(height: 14),
          const RkSection('Classes'),
          Wrap(spacing: 6, runSpacing: 0, children: [
            for (final c in widget.classes)
              FilterChip(label: Text('${c['name']}'), selected: _classes.contains(_i(c['id'])), onSelected: (v) => setState(() => v ? _classes.add(_i(c['id'])) : _classes.remove(_i(c['id'])))),
          ]),
          if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
          const SizedBox(height: 16),
          RkButton('Add', icon: Icons.check, busy: _busy, onPressed: _save),
        ]),
      ),
    );
  }
}
