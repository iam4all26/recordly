import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Future<bool> _confirm(BuildContext context, String title, String body) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes, continue')),
      ],
    ),
  );
  return r == true;
}

class _DateField extends StatelessWidget {
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  const _DateField({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final d = await showDatePicker(context: context, initialDate: value, firstDate: DateTime(2015), lastDate: DateTime.now().add(const Duration(days: 366)));
          if (d != null) onChanged(d);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20)),
          child: Text(_iso(value)),
        ),
      );
}

Color _statusColor(String s) => s == 'paid' ? Colors.green.shade700 : (s == 'processed' ? Colors.orange.shade800 : Colors.grey);

// ───────────────────── Run payroll and Payroll details ─────────────────────

/// One screen, two modes. [runMode] adds Generate, Mark paid and Delete. Without it the list is read-only and opens pay slips.
class PayrollScreen extends ConsumerStatefulWidget {
  final bool runMode;
  const PayrollScreen({super.key, this.runMode = true});

  @override
  ConsumerState<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends ConsumerState<PayrollScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _records = [], _months = [], _staff = [];
  int? _sessionId, _termId, _month = 1, _staffId;
  DateTime _start = DateTime.now(), _end = DateTime.now();
  final Set<int> _picked = {};
  bool _loading = true, _busy = false, _first = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  List<Map<String, dynamic>> get _termsOfSession => _terms.where((t) => _i(t['session_id']) == _sessionId).toList();

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _start = DateTime(n.year, n.month, 1);
    _end = DateTime(n.year, n.month + 1, 0);
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'payroll', query: {
        if (_sessionId != null) 'session_id': _sessionId,
        if (_termId != null) 'term_id': _termId,
      }) as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _records = _maps(d['records']);
      _months = _maps(d['months']);
      _staff = _maps(d['staff']);
      if (_first || _sessionId == null) {
        _sessionId = (d['current_session_id'] as num?)?.toInt();
        _termId = (d['current_term_id'] as num?)?.toInt();
        _first = false;
      }
      if (!_termsOfSession.any((t) => _i(t['id']) == _termId)) {
        final ts = _termsOfSession;
        _termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
      }
      _picked.removeWhere((id) => !_records.any((r) => _i(r['id']) == id));
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      if (mounted) _say(context, '${r['message'] ?? 'Done.'}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _generate() async {
    if (_sessionId == null || _termId == null || _month == null) return _say(context, 'Choose a term and a month.');
    if (_end.isBefore(_start)) return _say(context, 'The end date is before the start date.');
    final who = _staffId == null ? 'everyone with a salary' : '${_staff.firstWhere((s) => _i(s['id']) == _staffId)['name']}';
    final ok = await _confirm(context, 'Generate payroll',
        'Calculate month $_month pay for $who from ${_iso(_start)} to ${_iso(_end)}? Existing unpaid records for those staff are replaced. Loan repayments due and pending deductions will be taken.');
    if (!ok) return;
    await _post('payroll/generate', {
      'session_id': _sessionId,
      'term_id': _termId,
      'month': _month,
      'start_date': _iso(_start),
      'end_date': _iso(_end),
      if (_staffId != null) 'staff_id': _staffId,
    });
  }

  Future<void> _markPaid(Map<String, dynamic> r) async {
    final ok = await _confirm(context, 'Mark as paid', 'Mark ${r['staff']}\'s pay (${naira(r['net'] as num)}) as paid? Do this after you have transferred the money.');
    if (ok) await _post('payroll/mark-paid', {'id': r['id']});
  }

  Future<void> _markMonthPaid(int month) async {
    final ok = await _confirm(context, 'Mark month $month paid', 'Mark every processed record for month $month as paid? Do this after you have transferred the money.');
    if (ok) await _post('payroll/mark-paid', {'all': true, 'session_id': _sessionId, 'term_id': _termId, 'month': month});
  }

  Future<void> _deleteSelected() async {
    final ok = await _confirm(context, 'Delete records', 'Delete ${_picked.length} record(s)? Loan repayments and deductions they used go back to pending. Paid records are kept.');
    if (ok) await _post('payroll/delete', {'ids': _picked.toList()});
  }

  Future<void> _deleteMonth(int month) async {
    final ok = await _confirm(context, 'Delete month $month', 'Delete ALL unpaid payroll records for month $month? Loans and deductions they used go back to pending. Paid records are kept.');
    if (ok) await _post('payroll/delete', {'all': true, 'session_id': _sessionId, 'term_id': _termId, 'month': month});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final run = widget.runMode;
    return Scaffold(
      appBar: AppBar(title: Text(run ? 'Run payroll' : 'Payroll details'), actions: [
        if (!run)
          PdfButton(
            path: 'payroll/pdf',
            dialogTitle: 'Save payroll schedule',
            enabled: _sessionId != null && _termId != null,
            query: () => {'session_id': _sessionId, 'term_id': _termId},
          ),
        if (run && _picked.isNotEmpty) IconButton(tooltip: 'Delete selected', onPressed: _busy ? null : _deleteSelected, icon: const Icon(Icons.delete_outline)),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_error != null) ErrorBox(_error!),
          if (_sessions.isNotEmpty) ...[
            PickField<int?>(
              value: _sessionId,
              decoration: const InputDecoration(labelText: 'Session'),
              items: _sessions.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
              onChanged: (v) {
                _sessionId = v;
                final ts = _termsOfSession;
                _termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
                setState(() {});
                _load();
              },
            ),
            const SizedBox(height: 12),
            PickField<int?>(
              value: _termId,
              decoration: const InputDecoration(labelText: 'Term'),
              items: _termsOfSession.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
              onChanged: (v) {
                setState(() => _termId = v);
                _load();
              },
            ),
            const SizedBox(height: 16),
          ],
          if (run && _sessions.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Generate payroll', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  PickField<int?>(
                    value: _month,
                    decoration: const InputDecoration(labelText: 'Month'),
                    items: [1, 2, 3].map((m) => DropdownMenuItem<int?>(value: m, child: Text('Month $m'))).toList(),
                    onChanged: (v) => setState(() => _month = v),
                  ),
                  const SizedBox(height: 12),
                  _DateField(label: 'Pay period starts', value: _start, onChanged: (d) => setState(() => _start = d)),
                  const SizedBox(height: 12),
                  _DateField(label: 'Pay period ends', value: _end, onChanged: (d) => setState(() => _end = d)),
                  const SizedBox(height: 12),
                  PickField<int?>(
                    value: _staffId,
                    decoration: const InputDecoration(labelText: 'Staff'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('Everyone with a salary')),
                      ..._staff.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))),
                    ],
                    onChanged: (v) => setState(() => _staffId = v),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _generate, child: const Text('Generate payroll'))),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _records.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No payroll for this term yet.'))),
          for (final m in _months) ...[
            const SizedBox(height: 8),
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Month ${m['month']}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  Text('${m['count']} staff · ${m['paid']} paid', style: t.bodySmall),
                  const SizedBox(height: 4),
                  Text('Deductions ${naira(m['deductions'] as num)}   ·   Net ${naira(m['net'] as num)}', style: t.bodyMedium),
                  if (run) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      OutlinedButton(onPressed: _busy ? null : () => _markMonthPaid(_i(m['month'])), child: const Text('Mark month paid')),
                      TextButton(onPressed: _busy ? null : () => _deleteMonth(_i(m['month'])), child: const Text('Delete month')),
                    ]),
                  ],
                ]),
              ),
            ),
            for (final r in _records.where((r) => _i(r['month']) == _i(m['month'])))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Card(
                  child: ListTile(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PayrollSlipScreen(id: _i(r['id'])))).then((_) => _load()),
                    leading: run && r['status'] != 'paid'
                        ? Checkbox(value: _picked.contains(_i(r['id'])), onChanged: (v) => setState(() => v == true ? _picked.add(_i(r['id'])) : _picked.remove(_i(r['id']))))
                        : null,
                    title: Text('${r['staff']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('Base ${naira(r['base'] as num)} · Deductions ${naira(r['deductions'] as num)}\n${r['status']}${(r['bank'] ?? '').toString().isEmpty ? '' : ' · ${r['bank']}'}'),
                    isThreeLine: true,
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(naira(r['net'] as num), style: TextStyle(fontWeight: FontWeight.w800, color: _statusColor('${r['status']}'))),
                      if (run && r['status'] == 'processed')
                        InkWell(onTap: _busy ? null : () => _markPaid(r), child: const Padding(padding: EdgeInsets.all(4), child: Text('Mark paid', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)))),
                    ]),
                  ),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}

// ───────────────────────── One pay slip ─────────────────────────

class PayrollSlipScreen extends ConsumerStatefulWidget {
  final int id;
  const PayrollSlipScreen({super.key, required this.id});

  @override
  ConsumerState<PayrollSlipScreen> createState() => _PayrollSlipScreenState();
}

class _PayrollSlipScreenState extends ConsumerState<PayrollSlipScreen> {
  Map<String, dynamic>? _p, _att;
  List<Map<String, dynamic>> _deds = [];
  String? _error;

  static const _names = {
    'absenteeism': 'Absenteeism',
    'late_arrival': 'Late arrival',
    'misconduct': 'Misconduct',
    'loan_repayment': 'Loan repayment',
    'manual_deduction': 'Manual deduction',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'payroll/detail', query: {'id': widget.id}) as Map);
      _p = Map<String, dynamic>.from(d['payroll'] as Map);
      _att = Map<String, dynamic>.from(d['attendance'] as Map);
      _deds = _maps(d['deductions']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _p;
    return Scaffold(
      appBar: AppBar(title: const Text('Pay slip'), actions: [
        PdfButton(path: 'payroll/payslip/pdf', query: () => {'id': widget.id}, dialogTitle: 'Save pay slip', enabled: _p != null),
      ]),
      body: _error != null
          ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
          : p == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${p['staff']}', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                        Text('${p['session']} · ${p['term']} · Month ${p['month']}', style: t.bodyMedium),
                        Text('${p['start_date']} to ${p['end_date']}', style: t.bodySmall),
                        const SizedBox(height: 12),
                        _line('Base salary', naira(p['base'] as num)),
                        _line('Deductions', '- ${naira(p['deductions_total'] as num)}'),
                        const Divider(),
                        _line('Net salary', naira(p['net'] as num), bold: true),
                        const SizedBox(height: 6),
                        Text('Status: ${p['status']}', style: TextStyle(fontWeight: FontWeight.w700, color: _statusColor('${p['status']}'))),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_att != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Attendance in this period', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 8),
                          _line('Working days', '${_att!['working_days']}'),
                          _line('Present', '${_att!['present']}'),
                          _line('Absent', '${_att!['absent']}'),
                          _line('On leave', '${_att!['leave']}'),
                        ]),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Text('Deductions', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (_deds.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('No deductions. Full pay.')),
                  for (final d in _deds)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ExpansionTile(
                          title: Text('${_names[d['type']] ?? d['type']} (x${d['count']})', style: const TextStyle(fontWeight: FontWeight.w700)),
                          trailing: Text('- ${naira(d['amount'] as num)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          children: [
                            for (final e in _maps(d['events']))
                              ListTile(
                                dense: true,
                                title: Text('${e['description'] ?? ''}'),
                                subtitle: Text('${e['date'] ?? ''}${e['time'] != null ? ' · ${e['time']}' : ''}'),
                                trailing: e['amount'] != null ? Text(naira(num.tryParse('${e['amount']}') ?? 0)) : null,
                              ),
                          ],
                        ),
                      ),
                    ),
                ]),
    );
  }

  Widget _line(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
          Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
        ]),
      );
}

// ───────────────────────── Payroll calculator ─────────────────────────

class _Rule {
  String type;
  final TextEditingController fee;
  _Rule(this.type, num fee) : fee = TextEditingController(text: fee == 0 ? '' : '$fee');
  double calc(double base, int n) {
    final f = double.tryParse(fee.text.trim()) ?? 0;
    return type == 'percentage' ? (f / 100) * base * n : f * n;
  }
}

class _CalcRow {
  final int id;
  final String name;
  final TextEditingController base, absent = TextEditingController(), late = TextEditingController(), misc = TextEditingController(), custom = TextEditingController();
  _CalcRow(this.id, this.name, num base) : base = TextEditingController(text: base == 0 ? '' : '$base');
  void dispose() {
    for (final c in [base, absent, late, misc, custom]) {
      c.dispose();
    }
  }
}

/// A quick what-if calculator. Nothing here is saved.
class PayrollCalculatorScreen extends ConsumerStatefulWidget {
  const PayrollCalculatorScreen({super.key});

  @override
  ConsumerState<PayrollCalculatorScreen> createState() => _PayrollCalculatorScreenState();
}

class _PayrollCalculatorScreenState extends ConsumerState<PayrollCalculatorScreen> {
  final List<_CalcRow> _rows = [];
  _Rule _absent = _Rule('fixed', 0), _late = _Rule('fixed', 0), _misc = _Rule('fixed', 0);
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    for (final r in [_absent, _late, _misc]) {
      r.fee.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'payroll/calc-staff') as Map);
      for (final s in _maps(d['staff'])) {
        _rows.add(_CalcRow(_i(s['id']), '${s['name']}', s['base'] as num));
      }
      final rl = Map<String, dynamic>.from(d['rules'] as Map);
      _Rule mk(String k) {
        final m = Map<String, dynamic>.from(rl[k] as Map);
        return _Rule('${m['type']}', m['fee'] as num);
      }
      _absent = mk('absent');
      _late = mk('late');
      _misc = mk('misconduct');
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  double _num(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '')) ?? 0;

  ({double base, double ded, double net}) _of(_CalcRow r) {
    final b = _num(r.base);
    final ded = _absent.calc(b, int.tryParse(r.absent.text.trim()) ?? 0) +
        _late.calc(b, int.tryParse(r.late.text.trim()) ?? 0) +
        _misc.calc(b, int.tryParse(r.misc.text.trim()) ?? 0) +
        _num(r.custom);
    return (base: b, ded: ded, net: b - ded);
  }

  Widget _ruleField(String label, _Rule r) => Row(children: [
        Expanded(flex: 3, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
        SegmentedButton<String>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact, padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10))),
          segments: const [ButtonSegment(value: 'fixed', label: Text('₦')), ButtonSegment(value: 'percentage', label: Text('%'))],
          selected: {r.type == 'percentage' ? 'percentage' : 'fixed'},
          onSelectionChanged: (v) => setState(() => r.type = v.first),
        ),
        const SizedBox(width: 8),
        Expanded(flex: 2, child: TextField(controller: r.fee, onChanged: (_) => setState(() {}), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(isDense: true))),
      ]);

  Widget _numField(String label, TextEditingController c, {bool money = false}) => Expanded(
        child: Padding(
          padding: const EdgeInsets.only(right: 8, top: 8),
          child: TextField(
            controller: c,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.numberWithOptions(decimal: money),
            decoration: InputDecoration(labelText: label, isDense: true),
          ),
        ),
      );

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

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
                Text('Payroll Calculator', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Quick estimate (not saved)', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.calculate_outlined, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _total(BuildContext context, IconData icon, Color c, String value, String label, {bool strong = false}) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          color: strong ? c.withValues(alpha: 0.14) : cs.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: strong ? c.withValues(alpha: 0.5) : cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Column(children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(icon, size: 17, color: c),
          ),
          const SizedBox(height: 6),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)))),
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    double tb = 0, td = 0, tn = 0;
    for (final r in _rows) {
      final x = _of(r);
      if (x.base <= 0 && x.ded == 0) continue;
      tb += x.base;
      td += x.ded;
      tn += x.net;
    }
    return Scaffold(
      body: Column(children: [
        _header(context),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
                      Row(children: [
                        _total(context, Icons.layers_outlined, cs.primary, naira(tb), 'Total base'),
                        const SizedBox(width: 8),
                        _total(context, Icons.remove_circle_outline, Colors.red.shade500, naira(td), 'Total deductions'),
                        const SizedBox(width: 8),
                        _total(context, Icons.check_circle_outline, Colors.green.shade700, naira(tn), 'Total payable', strong: true),
                      ]),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Deduction rules', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                          Text('From School settings. Change them to try things out.', style: t.bodySmall),
                          const SizedBox(height: 12),
                          _ruleField('Absent day', _absent),
                          const SizedBox(height: 10),
                          _ruleField('Late arrival', _late),
                          const SizedBox(height: 10),
                          _ruleField('Misconduct', _misc),
                        ]),
                      ),
                      const SizedBox(height: 14),
                      Text('Staff (${_rows.length})', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 8),
                      for (final r in _rows)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                          child: ExpansionTile(
                            shape: const Border(),
                            collapsedShape: const Border(),
                            leading: CircleAvatar(
                              radius: 20,
                              backgroundColor: cs.primary.withValues(alpha: 0.12),
                              child: Text(_ini(r.name), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 13)),
                            ),
                            title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text('Net ${naira(_of(r).net)}', style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.w700)),
                            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 6, 14),
                            children: [
                              Row(children: [_numField('Base salary (₦)', r.base, money: true), _numField('Custom deduction (₦)', r.custom, money: true)]),
                              Row(children: [_numField('Absent days', r.absent), _numField('Late', r.late), _numField('Misconduct', r.misc)]),
                            ],
                          ),
                        ),
                    ]),
        ),
      ]),
    );
  }
}
