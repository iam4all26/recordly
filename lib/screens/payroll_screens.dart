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

String _pIni(String n) {
  final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
  return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
}

Widget _pHeader(BuildContext context, String title, String subtitle, {Widget? trailing}) {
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

BoxDecoration _pCard(ColorScheme cs) => BoxDecoration(
      color: cs.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
    );

Widget _pTile(ColorScheme cs, IconData icon, Color c, String value, String label) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(height: 6),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, maxLines: 1, style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant)),
        ]),
      ),
    );

Future<bool> _confirmRounded(BuildContext context, {required IconData icon, required String title, required String body, String yes = 'Yes, continue', bool danger = false}) async {
  final cs = Theme.of(context).colorScheme;
  final c = danger ? cs.error : cs.primary;
  final r = await showDialog<bool>(
    context: context,
    builder: (d) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(icon, color: c, size: 30),
          ),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13.5)),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel'))),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: danger ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError) : null,
                onPressed: () => Navigator.pop(d, true),
                child: Text(yes),
              ),
            ),
          ]),
        ]),
      ),
    ),
  );
  return r == true;
}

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
    final ok = await _confirmRounded(
      context,
      icon: Icons.calculate_outlined,
      title: 'Generate payroll?',
      body: 'Calculate Month $_month pay for $who from ${_iso(_start)} to ${_iso(_end)}?\n\nExisting unpaid records will be replaced. Loan repayments and pending deductions will be taken.',
    );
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final run = widget.runMode;
    return Scaffold(
      body: Column(children: [
        _pHeader(
          context,
          run ? 'Run payroll' : 'Payroll details',
          run ? 'Generate salaries for a term and month' : 'Review each staff pay slip',
          trailing: run
              ? null
              : Container(
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: PdfButton(color: Colors.white, 
                    path: 'payroll/pdf',
                    dialogTitle: 'Save payroll schedule',
                    enabled: _sessionId != null && _termId != null,
                    query: () => {'session_id': _sessionId, 'term_id': _termId},
                  ),
                ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              if (_error != null) ErrorBox(_error!),
              if (_sessions.isNotEmpty) ...[
                PickCard<int?>(
                  value: _sessionId,
                  label: 'Session',
                  icon: Icons.calendar_month_outlined,
                  items: _sessions.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
                  onChanged: (v) {
                    _sessionId = v;
                    final ts = _termsOfSession;
                    _termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
                    setState(() {});
                    _load();
                  },
                ),
                const SizedBox(height: 10),
                PickCard<int?>(
                  value: _termId,
                  label: 'Term',
                  icon: Icons.layers_outlined,
                  items: _termsOfSession.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
                  onChanged: (v) {
                    setState(() => _termId = v);
                    _load();
                  },
                ),
                const SizedBox(height: 14),
              ],
              if (run && _sessions.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: _pCard(cs),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Generate payroll', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    PickCard<int?>(
                      value: _month,
                      label: 'Month',
                      icon: Icons.event_outlined,
                      items: [1, 2, 3].map((m) => DropdownMenuItem<int?>(value: m, child: Text('Month $m'))).toList(),
                      onChanged: (v) => setState(() => _month = v),
                    ),
                    const SizedBox(height: 10),
                    _DateField(label: 'Pay period starts', value: _start, onChanged: (d) => setState(() => _start = d)),
                    const SizedBox(height: 10),
                    _DateField(label: 'Pay period ends', value: _end, onChanged: (d) => setState(() => _end = d)),
                    const SizedBox(height: 10),
                    PickCard<int?>(
                      value: _staffId,
                      label: 'Staff',
                      icon: Icons.groups_outlined,
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('Everyone with a salary')),
                        ..._staff.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))),
                      ],
                      onChanged: (v) => setState(() => _staffId = v),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _busy ? null : _generate,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Generate payroll'),
                    ),
                  ]),
                ),
              const SizedBox(height: 18),
              if (_months.isNotEmpty)
                Text('Payroll records', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface)),
              const SizedBox(height: 8),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _records.isEmpty && _error == null)
                Padding(padding: const EdgeInsets.all(20), child: Center(child: Text('No payroll for this term yet.', style: TextStyle(color: cs.onSurfaceVariant)))),
              for (final m in _months)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(
                          builder: (_) => PayrollMonthScreen(
                            sessionId: _sessionId,
                            termId: _termId,
                            month: _i(m['month']),
                            subtitle: '${_sessions.where((s) => _i(s['id']) == _sessionId).map((s) => s['name']).join()} · ${_termsOfSession.where((s) => _i(s['id']) == _termId).map((s) => s['name']).join()}',
                            runMode: run,
                          ),
                        ))
                        .then((_) => _load(quiet: true)),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: _pCard(cs),
                      child: Row(children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                          child: Icon(Icons.receipt_long_outlined, color: cs.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Month ${m['month']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            Text('${m['count']} staff · ${m['paid']} paid', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                          ]),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(naira(m['net'] as num), style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1E9E5A))),
                          Text('Net payable', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                        ]),
                        Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                      ]),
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

// ───────────────────────── Payroll - Month ─────────────────────────

/// One month of payroll: totals, Mark month paid, Delete month and a row for each staff member.
class PayrollMonthScreen extends ConsumerStatefulWidget {
  final int? sessionId, termId;
  final int month;
  final String subtitle;
  final bool runMode;
  const PayrollMonthScreen({super.key, required this.sessionId, required this.termId, required this.month, required this.subtitle, required this.runMode});

  @override
  ConsumerState<PayrollMonthScreen> createState() => _PayrollMonthScreenState();
}

class _PayrollMonthScreenState extends ConsumerState<PayrollMonthScreen> {
  List<Map<String, dynamic>> _records = [];
  Map<String, dynamic>? _m;
  bool _loading = true, _busy = false;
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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'payroll', query: {
        if (widget.sessionId != null) 'session_id': widget.sessionId,
        if (widget.termId != null) 'term_id': widget.termId,
      }) as Map);
      _records = _maps(d['records']).where((r) => _i(r['month']) == widget.month).toList();
      final ms = _maps(d['months']).where((x) => _i(x['month']) == widget.month).toList();
      _m = ms.isEmpty ? null : ms.first;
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

  Future<void> _markMonthPaid() async {
    final ok = await _confirmRounded(context,
        icon: Icons.check_circle_outline,
        title: 'Mark month ${widget.month} paid?',
        body: 'Every processed record for month ${widget.month} will be marked as paid. Do this after you have transferred the money.');
    if (ok) await _post('payroll/mark-paid', {'all': true, 'session_id': widget.sessionId, 'term_id': widget.termId, 'month': widget.month});
  }

  Future<void> _deleteMonth() async {
    final ok = await _confirmRounded(context,
        icon: Icons.delete_outline,
        danger: true,
        yes: 'Delete',
        title: 'Delete month ${widget.month}?',
        body: 'All unpaid payroll records for month ${widget.month} will be deleted. Loans and deductions they used go back to pending. Paid records are kept.');
    if (ok) await _post('payroll/delete', {'all': true, 'session_id': widget.sessionId, 'term_id': widget.termId, 'month': widget.month});
  }

  Future<void> _markPaid(Map<String, dynamic> r) async {
    final ok = await _confirmRounded(context,
        icon: Icons.check_circle_outline,
        title: 'Mark as paid?',
        body: '${r['staff']}\'s pay (${naira(r['net'] as num)}) will be marked as paid. Do this after you have transferred the money.');
    if (ok) await _post('payroll/mark-paid', {'id': r['id']});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final run = widget.runMode;
    final m = _m;
    num v(String k) => (m?[k] as num?) ?? 0;
    return Scaffold(
      body: Column(children: [
        _pHeader(context, 'Payroll - Month ${widget.month}', widget.subtitle),
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (m != null) ...[
                Row(children: [
                  _pTile(cs, Icons.groups_outlined, const Color(0xFF1E9E5A), '${v('count').toInt()}', 'Staff'),
                  const SizedBox(width: 8),
                  _pTile(cs, Icons.check_circle_outline, const Color(0xFF1E9E5A), '${v('paid').toInt()}', 'Paid'),
                  const SizedBox(width: 8),
                  _pTile(cs, Icons.receipt_long_outlined, const Color(0xFF6C4DD8), naira(v('deductions')), 'Deductions'),
                  const SizedBox(width: 8),
                  _pTile(cs, Icons.account_balance_wallet_outlined, const Color(0xFFE08A00), naira(v('net')), 'Net payable'),
                ]),
                if (run) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _markMonthPaid,
                    icon: const Icon(Icons.check),
                    label: const Text('Mark month paid'),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _busy ? null : _deleteMonth,
                    style: TextButton.styleFrom(foregroundColor: cs.error),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete month'),
                  ),
                ],
                const SizedBox(height: 10),
              ],
              if (!_loading && _records.isEmpty && _error == null)
                Padding(padding: const EdgeInsets.all(20), child: Center(child: Text('No payroll for this month.', style: TextStyle(color: cs.onSurfaceVariant)))),
              for (final r in _records)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PayrollSlipScreen(id: _i(r['id'])))).then((_) => _load(quiet: true)),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: _pCard(cs),
                      child: Row(children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: cs.primary.withValues(alpha: 0.12),
                          child: Text(_pIni('${r['staff']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 13)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${r['staff']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text('${naira(r['base'] as num)} - ${naira(r['deductions'] as num)}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                          ]),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(naira(r['net'] as num), style: TextStyle(fontWeight: FontWeight.w800, color: _statusColor('${r['status']}'))),
                          if (run && r['status'] == 'processed')
                            InkWell(
                              onTap: _busy ? null : () => _markPaid(r),
                              child: const Padding(padding: EdgeInsets.only(top: 4), child: Text('Mark paid', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                            )
                          else
                            Text('${r['status']}', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                        ]),
                        Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                      ]),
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

// ───────────────────────── One pay slip ─────────────────────────

const _dedNames = {
  'absenteeism': 'Absenteeism',
  'late_arrival': 'Late arrival',
  'misconduct': 'Misconduct',
  'loan_repayment': 'Loan',
  'manual_deduction': 'Manual deduction',
};

IconData _dedIcon(String t) {
  switch (t) {
    case 'absenteeism':
      return Icons.event_busy_outlined;
    case 'late_arrival':
      return Icons.timer_outlined;
    case 'misconduct':
      return Icons.warning_amber_rounded;
    case 'loan_repayment':
      return Icons.account_balance_wallet_outlined;
    default:
      return Icons.remove_circle_outline;
  }
}

Color _dedColor(String t) {
  switch (t) {
    case 'late_arrival':
      return const Color(0xFFE08A00);
    case 'loan_repayment':
      return const Color(0xFF1E9E5A);
    default:
      return const Color(0xFFE5484D);
  }
}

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

  void _attendance() {
    final a = _att;
    if (a == null) return;
    final cs = Theme.of(context).colorScheme;
    showAppSheet<void>(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Attendance in this period', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Row(children: [
            _pTile(cs, Icons.calendar_today_outlined, cs.primary, '${a['working_days']}', 'Working days'),
            const SizedBox(width: 8),
            _pTile(cs, Icons.check_circle_outline, const Color(0xFF1E9E5A), '${a['present']}', 'Present'),
            const SizedBox(width: 8),
            _pTile(cs, Icons.cancel_outlined, const Color(0xFFE5484D), '${a['absent']}', 'Absent'),
            const SizedBox(width: 8),
            _pTile(cs, Icons.beach_access_outlined, const Color(0xFFE08A00), '${a['leave']}', 'On leave'),
          ]),
        ]),
      ),
    );
  }

  Widget _nav(ColorScheme cs, IconData icon, String title, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: _pCard(cs),
            child: Row(children: [
              Icon(icon, color: cs.primary),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700))),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = _p;
    const green = Color(0xFF1E9E5A);
    return Scaffold(
      body: Column(children: [
        _pHeader(
          context,
          'Pay slip',
          '',
          trailing: Container(
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
            child: PdfButton(color: Colors.white, path: 'payroll/payslip/pdf', query: () => {'id': widget.id}, dialogTitle: 'Save pay slip', enabled: _p != null),
          ),
        ),
        Expanded(
          child: _error != null
              ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
              : p == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: _pCard(cs),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: cs.primary.withValues(alpha: 0.12),
                              child: Text(_pIni('${p['staff']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 18)),
                            ),
                            const SizedBox(width: 14),
                            Expanded(child: Text('${p['staff']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
                          ]),
                          const SizedBox(height: 14),
                          Row(children: [
                            Icon(Icons.calendar_today_outlined, size: 16, color: cs.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Expanded(child: Text('${p['session']} · ${p['term']} · Month ${p['month']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                          ]),
                          Padding(
                            padding: const EdgeInsets.only(left: 24, top: 2),
                            child: Text('Pay period: ${p['start_date']} to ${p['end_date']}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: green.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
                        child: Column(children: [
                          _line('Base salary', naira(p['base'] as num)),
                          _line('Total deductions', '- ${naira(p['deductions_total'] as num)}'),
                          const Divider(height: 18),
                          Row(children: [
                            const Expanded(child: Text('Net salary', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
                            Text(naira(p['net'] as num), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: green)),
                          ]),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(color: _statusColor('${p['status']}').withValues(alpha: 0.13), borderRadius: BorderRadius.circular(20)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(p['status'] == 'paid' ? Icons.check_circle_outline : Icons.schedule, size: 16, color: _statusColor('${p['status']}')),
                            const SizedBox(width: 6),
                            Text('Status: ${'${p['status']}'.isEmpty ? '' : '${p['status']}'[0].toUpperCase() + '${p['status']}'.substring(1)}',
                                style: TextStyle(fontWeight: FontWeight.w800, color: _statusColor('${p['status']}'))),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_att != null) _nav(cs, Icons.calendar_month_outlined, 'Attendance in this period', _attendance),
                      _nav(
                        cs,
                        Icons.receipt_long_outlined,
                        'Deduction details',
                        () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PayrollDeductionDetailsScreen(deductions: _deds))),
                      ),
                    ]),
        ),
      ]),
    );
  }

  Widget _line(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
          Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w700)),
        ]),
      );
}

// ───────────────────────── Deduction details ─────────────────────────

class PayrollDeductionDetailsScreen extends StatefulWidget {
  final List<Map<String, dynamic>> deductions;
  const PayrollDeductionDetailsScreen({super.key, required this.deductions});

  @override
  State<PayrollDeductionDetailsScreen> createState() => _PayrollDeductionDetailsScreenState();
}

class _PayrollDeductionDetailsScreenState extends State<PayrollDeductionDetailsScreen> {
  final Set<int> _all = {};

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _pHeader(context, 'Deduction details', ''),
        Expanded(
          child: widget.deductions.isEmpty
              ? Center(child: Text('No deductions. Full pay.', style: TextStyle(color: cs.onSurfaceVariant)))
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                  for (var i = 0; i < widget.deductions.length; i++) _card(cs, i, widget.deductions[i]),
                ]),
        ),
      ]),
    );
  }

  Widget _card(ColorScheme cs, int i, Map<String, dynamic> d) {
    final type = '${d['type']}';
    final c = _dedColor(type);
    final events = _maps(d['events']);
    final showAll = _all.contains(i);
    final shown = showAll || events.length <= 5 ? events : events.sublist(0, 5);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: _pCard(cs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
            child: Icon(_dedIcon(type), color: c),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('${_dedNames[type] ?? type} (x${d['count']})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          Text('- ${naira(d['amount'] as num)}', style: TextStyle(fontWeight: FontWeight.w800, color: cs.error)),
        ]),
        if (events.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: c.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              for (final e in shown)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        [if ((e['description'] ?? '').toString().isNotEmpty) '${e['description']}', if (e['date'] != null) '${e['date']}', if (e['time'] != null) '${e['time']}'].join(' · '),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    if (e['amount'] != null) Text(naira(num.tryParse('${e['amount']}') ?? 0), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ]),
                ),
              if (events.length > 5)
                InkWell(
                  onTap: () => setState(() => showAll ? _all.remove(i) : _all.add(i)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      Expanded(child: Text(showAll ? 'Show less' : '+${events.length - 5} more', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.primary))),
                      Icon(showAll ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: cs.primary),
                    ]),
                  ),
                ),
            ]),
          ),
        ],
      ]),
    );
  }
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
