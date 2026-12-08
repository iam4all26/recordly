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

  Widget _row(BuildContext context, String label, num collected, num expected) {
    final t = Theme.of(context).textTheme;
    final pct = expected > 0 ? collected / expected * 100 : (collected > 0 ? 100 : 0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
          Text('${naira(collected)} of ${naira(expected)}', style: t.bodySmall),
        ]),
        const SizedBox(height: 6),
        _Bar(pct),
      ]),
    );
  }

  Widget _stat(BuildContext context, String label, String value, {Color? color, String? note}) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: color))),
            if (note != null) Text(note, style: t.labelSmall?.copyWith(color: color ?? cs.onSurfaceVariant, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }

  Widget _classTable(BuildContext context, String title, String sub, List<Map<String, dynamic>> rows, {bool tuition = true}) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          Text(sub, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          if (rows.isEmpty) const Text('Nothing to show for this term.'),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text('${_n(r['progress']).round()}%', style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
                Text(
                    '${r['students']} ${tuition ? 'billable students' : 'students with extra charges'}${tuition ? '  |  ${naira(_n(r['unit_fee']))} each' : ''}',
                    style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 6),
                _Bar(_n(r['progress'])),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: Text('Expected ${naira(_n(r['expected']))}', style: t.bodySmall)),
                  Expanded(child: Text('Paid ${naira(_n(r['paid']))}', style: t.bodySmall)),
                  Text('Owing ${naira(_n(r['balance']))}', style: t.bodySmall?.copyWith(color: _n(r['balance']) > 0 ? Colors.red.shade600 : Colors.green.shade700, fontWeight: FontWeight.w700)),
                ]),
              ]),
            ),
        ]),
      ),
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
    final termsOf = _terms.where((x) => x['session_id'] == _sid).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Financial summary'), actions: [
        PdfButton(
          path: 'reports/financial/pdf',
          dialogTitle: 'Save financial summary',
          enabled: _d.isNotEmpty,
          query: () => {if (_sid != null) 'session_id': _sid, if (_tid != null) 'term_id': _tid},
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          if (_sessions.isNotEmpty) ...[
            PickField<int>(
              value: _sid,
              decoration: const InputDecoration(labelText: 'Session'),
              items: [for (final s in _sessions) DropdownMenuItem(value: s['id'] as int, child: Text('${s['name']}'))],
              onChanged: (v) {
                if (v == null) return;
                _sid = v;
                _tid = null;
                _load();
              },
            ),
            const SizedBox(height: 12),
            PickField<int>(
              value: termsOf.any((x) => x['id'] == _tid) ? _tid : null,
              decoration: const InputDecoration(labelText: 'Term'),
              items: [for (final s in termsOf) DropdownMenuItem(value: s['id'] as int, child: Text('${s['name']}'))],
              onChanged: (v) {
                if (v == null) return;
                _tid = v;
                _load();
              },
            ),
            const SizedBox(height: 14),
          ],
          if (_loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8), OutlinedButton(onPressed: _load, child: const Text('Try again'))],
          if (!_loading && _error == null && _d.isNotEmpty) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Collected this term', style: t.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  Text(naira(_n(col['total'])), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  _Bar(_n(_d['collection_rate'])),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: Text('Expected ${naira(_n(exp['total']))}', style: t.bodySmall)),
                    Text('${_n(_d['collection_rate'])}% collected', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 4),
                  Text('Still owing ${naira(_n(_d['outstanding']))}', style: t.bodyMedium?.copyWith(color: _n(_d['outstanding']) > 0 ? Colors.red.shade600 : Colors.green.shade700, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('${_d['students']} students  |  ${_d['freshers']} new this term', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
            ),
            const SizedBox(height: 4),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Where the money comes from', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  Text('A payment fills tuition first, then levies, then assigned fees.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 14),
                  _row(context, 'Tuition', _n(col['tuition']), _n(exp['tuition'])),
                  _row(context, 'Levies (new students)', _n(col['levies']), _n(exp['levies'])),
                  _row(context, 'Assigned fees', _n(col['assigned']), _n(exp['assigned'])),
                ]),
              ),
            ),
            const SizedBox(height: 4),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Money going out', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Row(children: [const Expanded(child: Text('Operating expenses')), Text(naira(_n(ex['operating'])), style: const TextStyle(fontWeight: FontWeight.w700))]),
                  const SizedBox(height: 6),
                  Row(children: [const Expanded(child: Text('Staff payroll')), Text(naira(_n(ex['payroll'])), style: const TextStyle(fontWeight: FontWeight.w700))]),
                  const Divider(height: 20),
                  Row(children: [const Expanded(child: Text('Total outflow', style: TextStyle(fontWeight: FontWeight.w800))), Text(naira(_n(ex['total'])), style: const TextStyle(fontWeight: FontWeight.w800))]),
                ]),
              ),
            ),
            const SizedBox(height: 4),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _stat(context, 'Net income so far', naira(net), color: net >= 0 ? Colors.green.shade700 : Colors.red.shade600, note: 'Collected minus outflow'),
              const SizedBox(width: 10),
              _stat(context, 'Projected profit', naira(proj), color: proj >= 0 ? Colors.green.shade700 : Colors.orange.shade800, note: proj >= 0 ? 'If every fee is paid' : 'Projected loss'),
            ]),
            const SizedBox(height: 12),
            _classTable(context, 'Class tuition', 'School fees only', _maps(_d['tuition_classes'])),
            _classTable(context, 'Extra fees and levies', 'Assigned charges and new-student levies', _maps(_d['extra_classes']), tuition: false),
          ],
        ]),
      ),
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
  bool _onlyIssues = false;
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

  /// One equal-size tile (same width, same height, one line for the label).
  Widget _count(BuildContext context, String label, int v, Color c) => Card(
        margin: EdgeInsets.zero,
        child: SizedBox(
          height: 78,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('$v', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: c)),
            const SizedBox(height: 2),
            FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: Theme.of(context).textTheme.labelMedium)),
          ]),
        ),
      );

  Widget _pickers() {
    final sessions = ((_d['sessions'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final terms = ((_d['terms'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).where((t) => t['session_id'] == _sessionId).toList();
    if (sessions.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      Row(children: [
        Expanded(
          child: PickField<int>(
            value: sessions.any((x) => x['id'] == _sessionId) ? _sessionId : null,
            decoration: const InputDecoration(labelText: 'Session'),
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
        const SizedBox(width: 12),
        Expanded(
          child: PickField<int>(
            value: terms.any((x) => x['id'] == _termId) ? _termId : null,
            decoration: const InputDecoration(labelText: 'Term'),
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
    var staff = _maps(_d['staff']);
    if (_onlyIssues) staff = staff.where((s) => _n(s['late']) > 0 || _n(s['absent']) > 0 || _n(s['flagged_count']) > 0).toList();
    final lastMonthStart = DateTime(now.year, now.month - 1, 1);
    final lastMonthEnd = DateTime(now.year, now.month, 0);
    return Scaffold(
      appBar: AppBar(title: const Text('Staff attendance'), actions: [
        PdfButton(
          path: 'reports/staff-attendance/pdf',
          dialogTitle: 'Save staff attendance',
          enabled: _d.isNotEmpty,
          query: () => {'from': _iso(_from), 'to': _iso(_to)}, // the period shown (a chosen term sets these dates)
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          _pickers(),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(label: const Text('This month'), selected: _termId == null && _iso(_from) == _iso(DateTime(now.year, now.month, 1)), onSelected: (_) => _preset(DateTime(now.year, now.month, 1), now)),
            ChoiceChip(label: const Text('Last month'), selected: _termId == null && _iso(_from) == _iso(lastMonthStart) && _iso(_to) == _iso(lastMonthEnd), onSelected: (_) => _preset(lastMonthStart, lastMonthEnd)),
            ActionChip(avatar: const Icon(Icons.date_range, size: 18), label: const Text('Pick dates'), onPressed: _custom),
          ]),
          const SizedBox(height: 8),
          Text('${_nice(_iso(_from))} to ${_nice(_iso(_to))}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          if (_loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8), OutlinedButton(onPressed: _load, child: const Text('Try again'))],
          if (!_loading && _error == null && _d.isNotEmpty) ...[
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 78,
              children: [
                _count(context, 'Staff', _n(_d['staff_count']).toInt(), cs.onSurface),
                _count(context, 'Working days', (_d['working_days'] as num).toInt(), cs.primary),
                _count(context, 'Days present', _n(tot['present']).toInt(), Colors.green.shade700),
                _count(context, 'Late', _n(tot['late']).toInt(), Colors.orange.shade800),
                _count(context, 'Absent', _n(tot['absent']).toInt(), Colors.red.shade600),
                _count(context, 'To review', _n(tot['flagged']).toInt(), Colors.purple.shade600),
              ],
            ),
            const SizedBox(height: 6),
            Text('Late means signing in after ${_d['late_after']}. Holidays and non-working days are left out. To review means a sign in or out made offline whose phone clock could not be verified, or whose time the server corrected.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Only staff with late, absent or review items'),
              value: _onlyIssues,
              onChanged: (v) => setState(() => _onlyIssues = v),
            ),
            if (staff.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No staff to show.'))),
            for (final s in staff)
              Card(
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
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
    );
  }
}
