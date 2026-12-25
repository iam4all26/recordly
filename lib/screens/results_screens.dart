import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/file_export.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

String _n(dynamic v, [int dp = 1]) {
  if (v == null) return '-';
  final d = (v as num).toDouble();
  return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(dp);
}

/// Session, term and class choices shared by the three screens.
class _Filters {
  List<Map<String, dynamic>> sessions = [], terms = [], classes = [], sections = [];
  List<String> subjectNames = [];
  bool canPickPeriod = true;
  int? sessionId, termId, classId;
}

/// Loads the choices from /results/options. Keeps what was already chosen when it is still valid.
Future<void> _loadFilters(AppController ctrl, _Filters f, String feature, {int? sessionId}) async {
  final d = Map<String, dynamic>.from(await ctrl.authed('GET', 'results/options', query: {'feature': feature, if (sessionId != null) 'session_id': sessionId}) as Map);
  f.sessions = _maps(d['sessions']);
  f.terms = _maps(d['terms']);
  f.classes = _maps(d['classes']);
  f.sections = _maps(d['sections']);
  f.subjectNames = ((d['subject_names'] as List?) ?? const []).map((e) => '$e').toList();
  f.canPickPeriod = d['can_pick_period'] == true;
  f.sessionId = _i(d['session_id']);
  final cur = Map<String, dynamic>.from(d['current'] as Map);
  if (f.termId == null || !f.terms.any((t) => _i(t['id']) == f.termId)) {
    final curTerm = _i(cur['term_id']);
    f.termId = f.terms.any((t) => _i(t['id']) == curTerm) ? curTerm : (f.terms.isNotEmpty ? _i(f.terms.first['id']) : null);
  }
}

Widget _rsHeader(BuildContext context, String title, String subtitle, {Widget? trailing}) {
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
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          if (trailing != null) trailing,
        ]),
      ),
    ),
  );
}

class _PeriodFields extends StatelessWidget {
  final _Filters f;
  final ValueChanged<int?> onSession;
  final ValueChanged<int?> onTerm;
  const _PeriodFields({required this.f, required this.onSession, required this.onTerm});

  @override
  Widget build(BuildContext context) {
    if (!f.canPickPeriod) return const SizedBox.shrink();
    return Column(children: [
      Row(children: [
        Expanded(
          child: PickCard<int>(
            label: 'Session',
            icon: Icons.event_note_outlined,
            value: f.sessionId,
            items: [for (final s in f.sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
            onChanged: onSession,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PickCard<int>(
            label: 'Term',
            icon: Icons.calendar_view_week_outlined,
            value: f.termId,
            items: [for (final t in f.terms) DropdownMenuItem(value: _i(t['id']), child: Text('${t['name']}'))],
            onChanged: onTerm,
          ),
        ),
      ]),
      const SizedBox(height: 10),
    ]);
  }
}

class _ClassField extends StatelessWidget {
  final _Filters f;
  final ValueChanged<int?> onChanged;
  const _ClassField({required this.f, required this.onChanged});

  @override
  Widget build(BuildContext context) => PickCard<int>(
        label: 'Class',
        icon: Icons.class_outlined,
        value: f.classId,
        items: [for (final c in f.classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
        onChanged: onChanged,
      );
}

// ------------------------------------------------------------------ View scores

class ViewScoresScreen extends ConsumerStatefulWidget {
  const ViewScoresScreen({super.key});

  @override
  ConsumerState<ViewScoresScreen> createState() => _ViewScoresScreenState();
}

class _ViewScoresScreenState extends ConsumerState<ViewScoresScreen> {
  final _f = _Filters();
  List<Map<String, dynamic>> _subjects = [], _rows = [];
  Map<String, dynamic> _limits = {};
  num _pass = 0, _total = 0;
  int? _subjectId;
  bool _loading = true, _loadingScores = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init({int? sessionId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _loadFilters(_ctrl, _f, 'scores', sessionId: sessionId);
      if (_f.classId != null && !_f.classes.any((c) => _i(c['id']) == _f.classId)) _f.classId = null;
      if (_f.classId == null && _f.classes.length == 1) _f.classId = _i(_f.classes.first['id']);
      if (_f.classId != null) await _fetch();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetch() async {
    if (_f.classId == null) return;
    setState(() => _loadingScores = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'results/scores', query: {
        'class_id': _f.classId,
        if (_f.sessionId != null) 'session_id': _f.sessionId,
        if (_f.termId != null) 'term_id': _f.termId,
        if (_subjectId != null) 'subject_id': _subjectId,
      }) as Map);
      _subjects = _maps(d['subjects']);
      _rows = _maps(d['rows']);
      _limits = Map<String, dynamic>.from(d['limits'] as Map);
      _pass = d['pass_mark'] as num;
      _total = d['total_obtainable'] as num;
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loadingScores = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final usesCa2 = _limits['uses_ca2'] == true;
    return Scaffold(
      body: Column(children: [
        _rsHeader(context, 'View scores', 'Check the scores entered for each subject.'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _init(sessionId: _f.sessionId),
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              _PeriodFields(
                f: _f,
                onSession: (v) {
                  _f.termId = null;
                  _subjectId = null;
                  _rows = [];
                  _init(sessionId: v);
                },
                onTerm: (v) {
                  setState(() {
                    _f.termId = v;
                    _subjectId = null;
                    _rows = [];
                  });
                  _fetch();
                },
              ),
              _ClassField(
                f: _f,
                onChanged: (v) {
                  setState(() {
                    _f.classId = v;
                    _subjectId = null;
                    _rows = [];
                    _subjects = [];
                  });
                  _fetch();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading || _loadingScores) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _f.classes.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('You have no class to show.'))),
              if (!_loading && !_loadingScores && _f.classId != null && _subjects.isEmpty && _error == null)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No scores have been entered for this class and term yet.'))),
              if (_subjects.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text('Subject', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                ),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in _subjects)
                    InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () {
                        setState(() => _subjectId = _i(s['id']));
                        _fetch();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                        decoration: BoxDecoration(
                          color: _subjectId == _i(s['id']) ? cs.primary : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Text('${s['name']}',
                            style: TextStyle(fontWeight: FontWeight.w700, color: _subjectId == _i(s['id']) ? cs.onPrimary : cs.onSurface)),
                      ),
                    ),
                ]),
                const SizedBox(height: 14),
              ],
              if (_subjectId != null && _rows.isNotEmpty)
                Container(
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 18,
                      headingRowColor: WidgetStatePropertyAll(cs.primary.withValues(alpha: 0.08)),
                      columns: [
                        const DataColumn(label: Text('Student', style: TextStyle(fontWeight: FontWeight.w800))),
                        DataColumn(label: Text(usesCa2 ? '1st CA (${_limits['max_ca1']})' : 'Test (${_limits['max_ca1']})', style: const TextStyle(fontWeight: FontWeight.w800)), numeric: true),
                        if (usesCa2) DataColumn(label: Text('2nd CA (${_limits['max_ca2']})', style: const TextStyle(fontWeight: FontWeight.w800)), numeric: true),
                        DataColumn(label: Text('Exam (${_limits['max_exam']})', style: const TextStyle(fontWeight: FontWeight.w800)), numeric: true),
                        DataColumn(label: Text('Total (${_n(_total)})', style: const TextStyle(fontWeight: FontWeight.w800)), numeric: true),
                      ],
                      rows: [
                        for (final r in _rows)
                          DataRow(cells: [
                            DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 160), child: Text('${r['name']}', overflow: TextOverflow.ellipsis))),
                            DataCell(Text(_n(r['ca1']))),
                            if (usesCa2) DataCell(Text(_n(r['ca2']))),
                            DataCell(Text(_n(r['exam']))),
                            DataCell(Text(_n(r['total']),
                                style: TextStyle(fontWeight: FontWeight.w800, color: r['total'] != null && (r['total'] as num) < _pass ? Colors.red : null))),
                          ]),
                      ],
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Broadsheet

class BroadsheetScreen extends ConsumerStatefulWidget {
  const BroadsheetScreen({super.key});

  @override
  ConsumerState<BroadsheetScreen> createState() => _BroadsheetScreenState();
}

class _BroadsheetScreenState extends ConsumerState<BroadsheetScreen> {
  final _f = _Filters();
  List<Map<String, dynamic>> _subjects = [], _rows = [];
  num _pass = 0;
  bool _loading = true, _loadingSheet = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init({int? sessionId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _loadFilters(_ctrl, _f, 'broadsheet', sessionId: sessionId);
      if (_f.classId != null && !_f.classes.any((c) => _i(c['id']) == _f.classId)) _f.classId = null;
      if (_f.classId != null) await _fetch();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetch() async {
    if (_f.classId == null) return;
    setState(() => _loadingSheet = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'results/broadsheet', query: {
        'class_id': _f.classId,
        if (_f.sessionId != null) 'session_id': _f.sessionId,
        if (_f.termId != null) 'term_id': _f.termId,
      }) as Map);
      _subjects = _maps(d['subjects']);
      _rows = _maps(d['rows']);
      _pass = d['pass_mark'] as num;
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loadingSheet = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _rsHeader(
          context,
          'Broadsheet',
          'Whole-class results on one sheet.',
          trailing: Container(
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              FileExportButton(
                color: Colors.white,
                path: 'results/broadsheet/xls',
                dialogTitle: 'Save broadsheet (Excel)',
                enabled: _f.classId != null && _rows.isNotEmpty,
                query: () => {
                  'class_id': _f.classId,
                  if (_f.sessionId != null) 'session_id': _f.sessionId,
                  if (_f.termId != null) 'term_id': _f.termId,
                },
              ),
              PdfButton(
                color: Colors.white,
                path: 'results/broadsheet/pdf',
                dialogTitle: 'Save broadsheet',
                enabled: _f.classId != null && _rows.isNotEmpty,
                query: () => {
                  'class_id': _f.classId,
                  if (_f.sessionId != null) 'session_id': _f.sessionId,
                  if (_f.termId != null) 'term_id': _f.termId,
                },
              ),
            ]),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _init(sessionId: _f.sessionId),
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              _PeriodFields(
                f: _f,
                onSession: (v) {
                  _f.termId = null;
                  _rows = [];
                  _init(sessionId: v);
                },
                onTerm: (v) {
                  setState(() {
                    _f.termId = v;
                    _rows = [];
                  });
                  _fetch();
                },
              ),
              _ClassField(
                f: _f,
                onChanged: (v) {
                  setState(() {
                    _f.classId = v;
                    _rows = [];
                    _subjects = [];
                  });
                  _fetch();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading || _loadingSheet) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && !_loadingSheet && _f.classId != null && _rows.isEmpty && _error == null)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No scores to show for this class and term.'))),
              if (_rows.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    Icon(Icons.info_outline, color: cs.primary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('${_rows.length} students  ·  ${_subjects.length} subjects. Scores below ${_n(_pass)} are in red.',
                          style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 14,
                      headingRowHeight: 56,
                      headingRowColor: WidgetStatePropertyAll(cs.primary.withValues(alpha: 0.08)),
                      columns: [
                        const DataColumn(label: Text('Pos', style: TextStyle(fontWeight: FontWeight.w800))),
                        const DataColumn(label: Text('Student', style: TextStyle(fontWeight: FontWeight.w800))),
                        for (final s in _subjects)
                          DataColumn(label: SizedBox(width: 64, child: Text('${s['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))), numeric: true),
                        const DataColumn(label: Text('Total', style: TextStyle(fontWeight: FontWeight.w800)), numeric: true),
                        const DataColumn(label: Text('Avg', style: TextStyle(fontWeight: FontWeight.w800)), numeric: true),
                      ],
                      rows: [
                        for (final r in _rows)
                          DataRow(cells: [
                            DataCell(Text('${r['position']}', style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary))),
                            DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: Text('${r['name']}', overflow: TextOverflow.ellipsis))),
                            for (final v in (r['scores'] as List))
                              DataCell(Text(_n(v), style: TextStyle(color: v != null && (v as num) < _pass ? Colors.red : null))),
                            DataCell(Text(_n(r['total']), style: const TextStyle(fontWeight: FontWeight.w700))),
                            DataCell(Text(_n(r['average'], 2), style: const TextStyle(fontWeight: FontWeight.w700))),
                          ]),
                      ],
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Top students

class TopStudentsScreen extends ConsumerStatefulWidget {
  const TopStudentsScreen({super.key});

  @override
  ConsumerState<TopStudentsScreen> createState() => _TopStudentsScreenState();
}

class _TopStudentsScreenState extends ConsumerState<TopStudentsScreen> {
  final _f = _Filters();
  final _min = TextEditingController();
  int? _sectionId;
  String _subject = '';
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true, _loadingRows = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _min.dispose();
    super.dispose();
  }

  Future<void> _init({int? sessionId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _loadFilters(_ctrl, _f, 'top', sessionId: sessionId);
      await _fetch();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetch() async {
    setState(() => _loadingRows = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'results/top', query: {
        if (_f.sessionId != null) 'session_id': _f.sessionId,
        if (_f.termId != null) 'term_id': _f.termId,
        if (_sectionId != null) 'section_id': _sectionId,
        if (_f.classId != null) 'class_id': _f.classId,
        if (_subject.isNotEmpty) 'subject_name': _subject,
        if (_min.text.trim().isNotEmpty) 'min_subjects': _min.text.trim(),
      }) as Map);
      _rows = _maps(d['rows']);
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loadingRows = false);
  }

  Color _medal(int pos) => pos == 1 ? const Color(0xFFFBBF24) : pos == 2 ? const Color(0xFF94A3B8) : const Color(0xFFFB923C);

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final classes = _sectionId == null ? _f.classes : _f.classes.where((c) => c['section_id'] == _sectionId).toList();
    return Scaffold(
      body: Column(children: [
        _rsHeader(
          context,
          'Top students',
          'See the highest performing students.',
          trailing: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.emoji_events_outlined, color: Colors.white),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _init(sessionId: _f.sessionId),
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              _PeriodFields(
                f: _f,
                onSession: (v) {
                  _f.termId = null;
                  _init(sessionId: v);
                },
                onTerm: (v) {
                  setState(() => _f.termId = v);
                  _fetch();
                },
              ),
              Row(children: [
                Expanded(
                  child: PickCard<int?>(
                    label: 'Section',
                    icon: Icons.layers_outlined,
                    value: _sectionId,
                    hint: 'All sections',
                    items: [const DropdownMenuItem<int?>(value: null, child: Text('All sections')), for (final s in _f.sections) DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))],
                    onChanged: (v) {
                      setState(() {
                        _sectionId = v;
                        _f.classId = null;
                      });
                      _fetch();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PickCard<int?>(
                    label: 'Class',
                    icon: Icons.groups_outlined,
                    value: _f.classId,
                    hint: 'All classes',
                    items: [const DropdownMenuItem<int?>(value: null, child: Text('All classes')), for (final c in classes) DropdownMenuItem<int?>(value: _i(c['id']), child: Text('${c['name']}'))],
                    onChanged: (v) {
                      setState(() => _f.classId = v);
                      _fetch();
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              PickCard<String>(
                label: 'Subject',
                icon: Icons.menu_book_outlined,
                value: _subject,
                items: [const DropdownMenuItem<String>(value: '', child: Text('Overall (all subjects)')), for (final s in _f.subjectNames) DropdownMenuItem<String>(value: s, child: Text(s))],
                onChanged: (v) {
                  setState(() => _subject = v ?? '');
                  _fetch();
                },
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                ),
                child: Row(children: [
                  Icon(Icons.star_outline, color: cs.primary),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Minimum subjects taken', style: TextStyle(fontWeight: FontWeight.w600))),
                  SizedBox(
                    width: 64,
                    child: TextField(
                      controller: _min,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _fetch(),
                      decoration: InputDecoration(
                        hintText: 'Any',
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                      ),
                    ),
                  ),
                  IconButton(icon: Icon(Icons.refresh, color: cs.primary), onPressed: _fetch),
                ]),
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading || _loadingRows) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && !_loadingRows && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No results match these filters.'))),
              for (final r in _rows)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  child: Row(children: [
                    SizedBox(
                      width: 34,
                      child: _i(r['position']) <= 3
                          ? Icon(Icons.workspace_premium, color: _medal(_i(r['position'])), size: 32)
                          : Center(child: Text('${r['position']}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                    ),
                    const SizedBox(width: 8),
                    PersonAvatar(name: '${r['name']}', radius: 22, studentId: int.tryParse('${r['student_id']}')),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text('${r['class']}  ·  ${r['subjects_taken']} subjects', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        Text('Total: ${_n(r['grand_total'])}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                      child: Text(_n(r['average'], 2), style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary, fontSize: 16)),
                    ),
                  ]),
                ),
              if (_rows.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text('Ranked by average score. Equal averages share a position.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
