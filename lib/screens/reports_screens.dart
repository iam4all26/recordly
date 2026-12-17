import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// "Monday 12 Sep 2025"
String _day(String s) {
  final d = DateTime.tryParse(s);
  return d == null ? s : '${_dayNames[d.weekday - 1]} ${d.day} ${_mon[d.month - 1]} ${d.year}';
}

String _nice(String s) {
  final d = DateTime.tryParse(s);
  return d == null ? s : '${d.day} ${_mon[d.month - 1]} ${d.year}';
}

class _Bar extends StatelessWidget {
  final num value; // 0 to 100
  final Color? color;
  const _Bar(this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        minHeight: 8,
        value: (value.clamp(0, 100)) / 100,
        backgroundColor: cs.outlineVariant.withValues(alpha: 0.5),
        color: color ?? (value >= 90 ? Colors.green.shade600 : cs.primary),
      ),
    );
  }
}

/// The website dashboard's Financials tab: what is expected, what came in, what is owed, what was spent and what is left.
class FinancialSummaryScreen extends ConsumerStatefulWidget {
  const FinancialSummaryScreen({super.key});

  @override
  ConsumerState<FinancialSummaryScreen> createState() => _FinancialSummaryScreenState();
}

class _FinancialSummaryScreenState extends ConsumerState<FinancialSummaryScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _d = {};
  List<Map<String, dynamic>> _sessions = [], _terms = [];
  int? _sid, _tid;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'reports/financial', query: {
        if (_sid != null) 'session_id': _sid,
        if (_tid != null) 'term_id': _tid,
      }) as Map);
      _d = d;
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _sid = (d['session_id'] as num?)?.toInt();
      _tid = (d['term_id'] as num?)?.toInt();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Widget _fsHeader(BuildContext context) {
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
              child: Text('Financial summary',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
            ),
            Container(
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: PdfButton(color: Colors.white, 
                path: 'reports/financial/pdf',
                dialogTitle: 'Save financial summary',
                enabled: _d.isNotEmpty,
                query: () => {if (_sid != null) 'session_id': _sid, if (_tid != null) 'term_id': _tid},
              ),
            ),
          ]),
        ),
      ),
    );
  }

  /// White rounded card used for every block on this screen.
  Widget _fsCard(BuildContext context, {required Widget child, Color? accent, EdgeInsetsGeometry padding = const EdgeInsets.all(14)}) {
    final cs = Theme.of(context).colorScheme;
    final inner = Padding(padding: padding, child: child);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: accent == null
            ? inner
            : IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(width: 5, color: accent),
                  Expanded(child: inner),
                ]),
              ),
      ),
    );
  }

  Widget _fsTile(BuildContext context, IconData icon, {Color? color, double size = 44}) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
      child: Icon(icon, color: c, size: size * 0.5),
    );
  }

  Widget _fsTitle(BuildContext context, IconData icon, String title, [String? sub]) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _fsTile(context, icon),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: EdgeInsets.only(top: sub == null ? 11 : 0),
            child: Text(title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          ),
          if (sub != null) Text(sub, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ]),
      ),
    ]);
  }

  Widget _row(BuildContext context, String label, num collected, num expected) {
    final t = Theme.of(context).textTheme;
    final pct = expected > 0 ? collected / expected * 100 : (collected > 0 ? 100 : 0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800))),
          Text('${naira(collected)} of ${naira(expected)}', style: t.bodySmall),
        ]),
        const SizedBox(height: 6),
        _Bar(pct),
      ]),
    );
  }

  Widget _stat(BuildContext context, IconData icon, String label, String value, Color color) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.18)),
        ),
        child: Row(children: [
          _fsTile(context, icon, color: color, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: color)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _classTable(BuildContext context, IconData icon, String title, String sub, List<Map<String, dynamic>> rows, {bool tuition = true}) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return _fsCard(
      context,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _fsTitle(context, icon, title, sub),
        const SizedBox(height: 12),
        if (rows.isEmpty) Text('Nothing to show for this term.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        for (final r in rows)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                Text('${_n(r['progress']).round()}%', style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
              Text(
                  '${r['students']} ${tuition ? 'billable students' : 'students with extra charges'}${tuition ? '  |  ${naira(_n(r['unit_fee']))} each' : ''}',
                  style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(height: 8),
              _Bar(_n(r['progress'])),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: Text('Expected ${naira(_n(r['expected']))}', style: t.bodySmall)),
                Expanded(child: Text('Paid ${naira(_n(r['paid']))}', style: t.bodySmall)),
                Text('Owing ${naira(_n(r['balance']))}',
                    style: t.bodySmall?.copyWith(color: _n(r['balance']) > 0 ? Colors.red.shade600 : Colors.green.shade700, fontWeight: FontWeight.w800)),
              ]),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final exp = Map<String, dynamic>.from((_d['expected'] ?? {}) as Map);
    final col = Map<String, dynamic>.from((_d['collected'] ?? {}) as Map);
    final ex = Map<String, dynamic>.from((_d['expenses'] ?? {}) as Map);
    final net = _n(_d['net_income']);
    final proj = _n(_d['projected_profit']);
    final owing = _n(_d['outstanding']);
    final termsOf = _terms.where((x) => x['session_id'] == _sid).toList();
    return Scaffold(
      body: Column(children: [
        _fsHeader(context),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
              if (_sessions.isNotEmpty) ...[
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: PickCard<int>(
                      label: 'Session',
                      icon: Icons.calendar_month_outlined,
                      value: _sid,
                      items: [for (final s in _sessions) DropdownMenuItem(value: s['id'] as int, child: Text('${s['name']}'))],
                      onChanged: (v) {
                        if (v == null) return;
                        _sid = v;
                        _tid = null;
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PickCard<int>(
                      label: 'Term',
                      icon: Icons.layers_outlined,
                      value: termsOf.any((x) => x['id'] == _tid) ? _tid : null,
                      items: [for (final s in termsOf) DropdownMenuItem(value: s['id'] as int, child: Text('${s['name']}'))],
                      onChanged: (v) {
                        if (v == null) return;
                        _tid = v;
                        _load();
                      },
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
              ],
              if (_loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
              if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8), OutlinedButton(onPressed: _load, child: const Text('Try again'))],
              if (!_loading && _error == null && _d.isNotEmpty) ...[
                _fsCard(
                  context,
                  accent: Colors.orange.shade600,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      _fsTile(context, Icons.savings_outlined, size: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Collected this term', style: t.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(naira(_n(col['total'])), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
                          ),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    _Bar(_n(_d['collection_rate'])),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: Text('Expected ${naira(_n(exp['total']))}', style: t.bodySmall)),
                      Text('${_n(_d['collection_rate'])}% collected', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 4),
                    Text('Still owing ${naira(owing)}',
                        style: t.titleSmall?.copyWith(color: owing > 0 ? Colors.red.shade600 : Colors.green.shade700, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Row(children: [
                      Icon(Icons.people_outline, size: 16, color: cs.onSurfaceVariant),
                      const SizedBox(width: 6),
                      Expanded(child: Text('${_d['students']} students  |  ${_d['freshers']} new this term', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant))),
                    ]),
                  ]),
                ),
                _fsCard(
                  context,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _fsTitle(context, Icons.bar_chart_rounded, 'Where the money comes from', 'A payment fills tuition first, then levies, then assigned fees.'),
                    const SizedBox(height: 14),
                    _row(context, 'Tuition', _n(col['tuition']), _n(exp['tuition'])),
                    _row(context, 'Levies (new students)', _n(col['levies']), _n(exp['levies'])),
                    _row(context, 'Assigned fees', _n(col['assigned']), _n(exp['assigned'])),
                  ]),
                ),
                _fsCard(
                  context,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _fsTitle(context, Icons.assignment_outlined, 'Money going out'),
                    const SizedBox(height: 12),
                    Row(children: [const Expanded(child: Text('Operating expenses')), Text(naira(_n(ex['operating'])), style: const TextStyle(fontWeight: FontWeight.w700))]),
                    const SizedBox(height: 6),
                    Row(children: [const Expanded(child: Text('Staff payroll')), Text(naira(_n(ex['payroll'])), style: const TextStyle(fontWeight: FontWeight.w700))]),
                    Divider(height: 20, color: cs.outlineVariant.withValues(alpha: 0.6)),
                    Row(children: [const Expanded(child: Text('Total outflow', style: TextStyle(fontWeight: FontWeight.w800))), Text(naira(_n(ex['total'])), style: const TextStyle(fontWeight: FontWeight.w800))]),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _stat(context, Icons.bar_chart_rounded, 'Net income so far', naira(net), net >= 0 ? Colors.green.shade700 : Colors.red.shade600),
                    const SizedBox(width: 10),
                    _stat(context, Icons.savings_outlined, 'Projected profit', naira(proj), proj >= 0 ? Colors.green.shade700 : Colors.orange.shade800),
                  ]),
                ),
                _classTable(context, Icons.school_outlined, 'Class tuition', 'School fees only', _maps(_d['tuition_classes'])),
                _classTable(context, Icons.sell_outlined, 'Extra fees and levies', 'Assigned charges and new-student levies.', _maps(_d['extra_classes']), tuition: false),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Who came in, who was late and who was absent over a period, using the payroll's own rules.
class StaffAttendanceReportScreen extends ConsumerStatefulWidget {
  const StaffAttendanceReportScreen({super.key});

  @override
  ConsumerState<StaffAttendanceReportScreen> createState() => _StaffAttendanceReportScreenState();
}

class _StaffAttendanceReportScreenState extends ConsumerState<StaffAttendanceReportScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _d = {};
  late DateTime _from, _to;
  int? _sessionId, _termId; // a chosen term replaces the dates

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _from = DateTime(n.year, n.month, 1);
    _to = n;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'reports/staff-attendance',
          query: _termId != null ? {'session_id': _sessionId, 'term_id': _termId} : {'from': _iso(_from), 'to': _iso(_to)}) as Map);
      final f = DateTime.tryParse('${_d['from']}'), t = DateTime.tryParse('${_d['to']}');
      if (f != null && t != null) {
        _from = f;
        _to = t;
      }
      _sessionId ??= (_d['session_id'] as num?)?.toInt();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _preset(DateTime a, DateTime b) {
    _from = a;
    _to = b;
    _termId = null; // dates were chosen, not a term
    _load();
  }

  /// Marks an offline record as checked by the admin; it then stops being listed.
  Future<void> _approve(String id) async {
    try {
      await _ctrl.authed('POST', 'reports/staff-attendance/review', body: {'client_id': id});
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Record approved.')));
      _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not approve. Check your connection.')));
    }
  }

  /// Opens the sign in / out position in the phone's maps app.
  Future<void> _openMap(dynamic loc, String label) async {
    if (loc is! List || loc.length < 2) return;
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=${loc[0]},${loc[1]}');
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open the map for $label.')));
  }

  Future<void> _custom() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _from, end: _to.isAfter(DateTime.now()) ? DateTime.now() : _to),
    );
    if (r != null) _preset(r.start, r.end);
  }

  /// One equal-size stat tile: coloured icon circle, big number, one-line label.
  Widget _count(BuildContext context, String label, int v, Color c, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: c.withValues(alpha: 0.14), shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: c),
        ),
        const SizedBox(height: 4),
        Text('$v', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: Theme.of(context).textTheme.labelMedium)),
      ]),
    );
  }

  String _filter = 'all'; // all | late | absent
  String _q = '';

  Widget _header(BuildContext context) {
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
                Text('Staff Attendance', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Attendance summary and records', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.event_available_outlined, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pill(BuildContext context, String label, bool on, VoidCallback tap, {IconData? icon}) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: tap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: on ? cs.primary : cs.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 17, color: on ? cs.onPrimary : cs.primary), const SizedBox(width: 6)],
          Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: on ? cs.onPrimary : cs.onSurface)),
        ]),
      ),
    );
  }

  Widget _tab(BuildContext context, String key, String label, int n) {
    final cs = Theme.of(context).colorScheme;
    final on = _filter == key;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _filter = key),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? cs.primary : Colors.transparent, borderRadius: BorderRadius.circular(14)),
          child: Text('$label ($n)', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: on ? cs.onPrimary : cs.onSurface)),
        ),
      ),
    );
  }

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  Widget _pickers() {
    final sessions = ((_d['sessions'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final terms = ((_d['terms'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).where((t) => t['session_id'] == _sessionId).toList();
    if (sessions.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      Row(children: [
        Expanded(
          child: PickCard<int>(
            value: sessions.any((x) => x['id'] == _sessionId) ? _sessionId : null,
            label: 'Session',
            icon: Icons.calendar_month_outlined,
            items: [for (final x in sessions) DropdownMenuItem(value: x['id'] as int, child: Text('${x['name']}'))],
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _sessionId = v;
                _termId = null;
              });
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PickCard<int>(
            value: terms.any((x) => x['id'] == _termId) ? _termId : null,
            label: 'Term',
            icon: Icons.layers_outlined,
            items: [for (final x in terms) DropdownMenuItem(value: x['id'] as int, child: Text('${x['name']}'))],
            onChanged: (v) {
              if (v == null) return;
              _termId = v;
              _load();
            },
          ),
        ),
      ]),
      const SizedBox(height: 12),
    ]);
  }

  /// A titled, tinted block with one row per day.
  Widget _section(BuildContext context, String title, MaterialColor color, List<Widget> rows, {required IconData icon, String? hint}) {
    final t = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? color.shade900.withValues(alpha: 0.35) : color.shade50;
    final line = dark ? color.shade700.withValues(alpha: 0.5) : color.shade100;
    final head = dark ? color.shade200 : color.shade800;
    final soft = dark ? color.shade300 : color.shade700;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 18, color: soft),
          const SizedBox(width: 8),
          Expanded(child: Text(rows.isEmpty ? title : '$title (${rows.length})', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: head))),
        ]),
        if (hint != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint, style: t.bodySmall?.copyWith(color: soft))),
        if (rows.isNotEmpty) const SizedBox(height: 6),
        for (var k = 0; k < rows.length; k++) ...[
          if (k > 0) Divider(height: 1, color: line),
          rows[k],
        ],
      ]),
    );
  }

  /// One day: the day name and date on the left, optional detail and a trailing widget on the right.
  Widget _dayRow(BuildContext context, String day, {String? middle, String? note, Widget? trailing}) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(day, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            if (middle != null) Text(middle, style: t.bodySmall),
            if (note != null && note.isNotEmpty) Text(note, style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
          ]),
        ),
        if (trailing != null) trailing,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final tot = Map<String, dynamic>.from((_d['totals'] ?? {}) as Map);
    final all = _maps(_d['staff']);
    final nLate = all.where((x) => _n(x['late']) > 0).length;
    final nAbsent = all.where((x) => _n(x['absent']) > 0).length;
    final q = _q.toLowerCase();
    var staff = all.where((x) {
      if (_filter == 'late' && _n(x['late']) <= 0) return false;
      if (_filter == 'absent' && _n(x['absent']) <= 0) return false;
      return q.isEmpty || '${x['name']}'.toLowerCase().contains(q);
    }).toList();
    final lastMonthStart = DateTime(now.year, now.month - 1, 1);
    final lastMonthEnd = DateTime(now.year, now.month, 0);
    return Scaffold(
      body: Column(children: [
        _header(context),
        Expanded(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 32), children: [
          _pickers(),
          Row(children: [
            _pill(context, 'This month', _termId == null && _iso(_from) == _iso(DateTime(now.year, now.month, 1)), () => _preset(DateTime(now.year, now.month, 1), now)),
            const SizedBox(width: 8),
            _pill(context, 'Last month', _termId == null && _iso(_from) == _iso(lastMonthStart) && _iso(_to) == _iso(lastMonthEnd), () => _preset(lastMonthStart, lastMonthEnd)),
            const SizedBox(width: 8),
            _pill(context, 'Pick Dates', false, _custom, icon: Icons.date_range),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Text('${_nice(_iso(_from))} to ${_nice(_iso(_to))}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant))),
            PdfButton(
              path: 'reports/staff-attendance/pdf',
              dialogTitle: 'Save staff attendance',
              enabled: _d.isNotEmpty,
              query: () => {'from': _iso(_from), 'to': _iso(_to)}, // the period shown (a chosen term sets these dates)
            ),
          ]),
          const SizedBox(height: 8),
          if (_loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8), OutlinedButton(onPressed: _load, child: const Text('Try again'))],
          if (!_loading && _error == null && _d.isNotEmpty) ...[
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 98,
              children: [
                _count(context, 'Staff', _n(_d['staff_count']).toInt(), cs.primary, Icons.groups_2_outlined),
                _count(context, 'Working Days', (_d['working_days'] as num).toInt(), Colors.blue.shade600, Icons.calendar_month_outlined),
                _count(context, 'Days Present', _n(tot['present']).toInt(), Colors.green.shade700, Icons.check_circle_outline),
                _count(context, 'Late', _n(tot['late']).toInt(), Colors.orange.shade800, Icons.schedule),
                _count(context, 'Absent', _n(tot['absent']).toInt(), Colors.red.shade600, Icons.cancel_outlined),
                _count(context, 'To Review', _n(tot['flagged']).toInt(), Colors.purple.shade600, Icons.visibility_outlined),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline, color: cs.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text('Late means signing in after ${_d['late_after']}. Holidays and non-working days are left out. To review means a sign in or out made offline whose phone clock could not be verified, or whose time the server corrected.', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
              ]),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
              child: Row(children: [
                _tab(context, 'all', 'All Staff', all.length),
                _tab(context, 'late', 'Late', nLate),
                _tab(context, 'absent', 'Absent', nAbsent),
              ]),
            ),
            const SizedBox(height: 10),
            TextField(
              onChanged: (v) => setState(() => _q = v.trim()),
              decoration: const InputDecoration(hintText: 'Search staff...', prefixIcon: Icon(Icons.search)),
            ),
            const SizedBox(height: 10),
            if (staff.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No staff to show.'))),
            for (final s in staff)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: CircleAvatar(
                    radius: 22,
                    backgroundColor: cs.primary.withValues(alpha: 0.12),
                    child: Text(_ini('${s['name']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 14)),
                  ),
                  title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(spacing: 10, runSpacing: 2, children: [
                      Text('Present ${s['present']}'),
                      Text('Late ${s['late']}'),
                      Text('Absent ${s['absent']}'),
                      Text('${s['rate']}%', style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (_n(s['flagged_count']) > 0) Text('To review ${s['flagged_count']}', style: TextStyle(color: Colors.purple.shade600, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  trailing: _n(s['absent']) > 0 || _n(s['late']) > 0 || _n(s['flagged_count']) > 0
                      ? Icon(Icons.warning_amber_rounded, color: _n(s['absent']) > 0 ? Colors.red.shade600 : (_n(s['flagged_count']) > 0 ? Colors.purple.shade600 : Colors.orange.shade700))
                      : Icon(Icons.check_circle, color: Colors.green.shade600),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_n(s['late']) == 0 && _n(s['absent']) == 0 && _n(s['flagged_count']) == 0)
                      _section(context, 'On time every working day', Colors.green, [], icon: Icons.check_circle),
                    if (_n(s['flagged_count']) > 0)
                      _section(context, 'To review (offline records)', Colors.purple, [
                        for (final f in _maps(s['flagged']))
                          _dayRow(context, _day('${f['date']}'),
                              middle: '${f['action']} recorded ${f['recorded']}'
                                  '${f['phone_said'] != null && f['phone_said'] != f['recorded'] ? ' (phone said ${f['phone_said']})' : ''}',
                              note: '${f['reason']}',
                              trailing: TextButton(onPressed: () => _approve('${f['id']}'), child: const Text('Approve'))),
                      ], icon: Icons.flag_outlined),
                    if (_n(s['late']) > 0)
                      _section(context, 'Late days', Colors.orange, [
                        for (final l in _maps(s['late_list']))
                          _dayRow(context, _day('${l['date']}'), trailing: Text('${l['time']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                      ], icon: Icons.schedule),
                    if (_n(s['absent']) > 0)
                      _section(context, 'Absent days', Colors.red, [
                        for (final d in (s['absent_list'] as List)) _dayRow(context, _day('$d')),
                      ], icon: Icons.event_busy),
                    if (_maps(s['times']).isNotEmpty)
                      _section(context, 'Sign in and sign out', Colors.blueGrey, [
                        for (final r in _maps(s['times']))
                          _dayRow(context, _day('${r['date']}'),
                              middle: 'In ${r['in'] ?? '--'}    Out ${r['out'] ?? '--'}',
                              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                if (r['in_loc'] != null)
                                  IconButton(
                                    tooltip: 'Where ${s['name']} signed in',
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(Icons.login, size: 20, color: Colors.green.shade700),
                                    onPressed: () => _openMap(r['in_loc'], 'sign in'),
                                  ),
                                if (r['out_loc'] != null)
                                  IconButton(
                                    tooltip: 'Where ${s['name']} signed out',
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(Icons.logout, size: 20, color: Colors.orange.shade800),
                                    onPressed: () => _openMap(r['out_loc'], 'sign out'),
                                  ),
                              ])),
                      ], icon: Icons.access_time, hint: 'Tap an arrow to see the place on the map.'),
                  ],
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
