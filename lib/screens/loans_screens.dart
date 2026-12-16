import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

String _day(dynamic v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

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

Color _statusColor(String s) {
  switch (s) {
    case 'disbursed':
      return Colors.green.shade700;
    case 'approved':
      return Colors.blue.shade700;
    case 'declined':
      return Colors.red.shade700;
    default:
      return Colors.orange.shade800;
  }
}

String _ini(String n) {
  final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
  return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
}

Widget _loanHeader(BuildContext context, String title, String subtitle, IconData icon) {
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
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: Colors.white),
          ),
        ]),
      ),
    ),
  );
}

Widget _statusPill(String label, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
      child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c)),
    );

/// Loans (admin: approve or decline) and Loan payments (admin or bursar: pay out and track repayments).
class LoansScreen extends ConsumerStatefulWidget {
  final bool payoutMode;
  const LoansScreen({super.key, this.payoutMode = false});

  @override
  ConsumerState<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends ConsumerState<LoansScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _loans = [];
  Map<String, dynamic> _stats = {};
  int? _sessionId, _termId;
  String _status = 'all';
  bool _isAdmin = false, _loading = true, _busy = false, _first = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  List<Map<String, dynamic>> get _termsOfSession => _terms.where((t) => _i(t['session_id']) == _sessionId).toList();

  @override
  void initState() {
    super.initState();
    _status = widget.payoutMode ? 'approved' : 'all';
    _load();
  }

  Map<String, String> get _filters => widget.payoutMode || !_isAdmin
      ? {'approved': 'Ready to pay out', 'disbursed': 'Paid out', 'all': 'Both'}
      : {'all': 'All', 'pending': 'Pending', 'approved': 'Approved', 'disbursed': 'Disbursed', 'declined': 'Declined'};

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'loans', query: {
        if (_sessionId != null) 'session_id': _sessionId,
        if (_termId != null) 'term_id': _termId,
        'status': _status,
      }) as Map);
      _isAdmin = d['is_admin'] == true;
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _loans = _maps(d['loans']);
      _stats = Map<String, dynamic>.from(d['stats'] as Map);
      if (_first) {
        _sessionId = (d['current_session_id'] as num?)?.toInt();
        _termId = (d['current_term_id'] as num?)?.toInt();
        _first = false;
      }
      if (!_filters.containsKey(_status)) _status = _filters.keys.first;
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

  Future<void> _review(Map<String, dynamic> l, String action) async {
    final notes = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(action == 'approved' ? 'Approve loan' : 'Decline loan'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${l['staff']} asked for ${naira(l['amount'] as num)} (${l['plan']}).'),
          const SizedBox(height: 10),
          TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Note to the staff member (optional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action == 'approved' ? 'Approve' : 'Decline')),
        ],
      ),
    );
    final text = notes.text.trim();
    notes.dispose();
    if (go == true) await _post('loans/review', {'loan_id': l['id'], 'action': action, 'notes': text});
  }

  Future<void> _disburse(Map<String, dynamic> l) async {
    final lump = l['plan'] == 'monthly';
    final ok = await _confirm(context, 'Pay out loan',
        'Pay ${naira(l['amount'] as num)} to ${l['staff']}? ${lump ? 'It will be taken in one amount at the next salary.' : 'It will be spread across the months of the term.'} Do this after you have handed over the money.');
    if (ok) await _post('loans/disburse', {'loan_id': l['id']});
  }

  void _schedule(Map<String, dynamic> l) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _RepaymentsScreen(loanId: _i(l['id']), staff: '${l['staff']}', canRecord: _isAdmin))).then((_) => _load());
  }

  final Set<int> _picked = {};

  num _amt(Map<String, dynamic> l) => (l['amount'] as num);

  Future<void> _payoutSelected() async {
    final sel = _loans.where((l) => _picked.contains(_i(l['id']))).toList();
    if (sel.isEmpty) return;
    final total = sel.fold<num>(0, (a, l) => a + _amt(l));
    final ok = await _confirm(context, 'Pay out ${sel.length} loan${sel.length == 1 ? '' : 's'}',
        'Pay out ${naira(total)} to ${sel.length == 1 ? sel.first['staff'] : '${sel.length} staff members'}? Do this after you have handed over the money.');
    if (!ok) return;
    setState(() => _busy = true);
    var done = 0;
    String? err;
    for (final l in sel) {
      try {
        await _ctrl.authed('POST', 'loans/disburse', body: {'loan_id': l['id']});
        done++;
      } on ApiException catch (e) {
        err = e.message;
        break;
      } catch (_) {
        err = 'Could not complete. Check your connection.';
        break;
      }
    }
    _picked.clear();
    if (mounted) _say(context, err ?? '$done loan${done == 1 ? '' : 's'} paid out.');
    await _load(quiet: true);
    if (mounted) setState(() => _busy = false);
  }

  Widget _stat(BuildContext context, IconData icon, Color c, String value, String label) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))),
        ]),
      ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> l) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final status = '${l['status']}';
    final tone = _statusColor(status);
    final id = _i(l['id']);
    final selectable = widget.payoutMode && status == 'approved';
    final on = _picked.contains(id);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: on ? cs.primary.withValues(alpha: 0.6) : cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: selectable ? () => setState(() => on ? _picked.remove(id) : _picked.add(id)) : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (selectable) Checkbox(value: on, onChanged: (v) => setState(() => v == true ? _picked.add(id) : _picked.remove(id))),
              CircleAvatar(
                radius: 22,
                backgroundColor: cs.primary.withValues(alpha: 0.12),
                child: Text(_ini('${l['staff']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 14)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${l['staff']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text('${naira(_amt(l))}  ·  ${l['plan'] == 'monthly' ? 'Repay next salary' : 'Repay over the term'}', style: t.bodySmall),
                  if (!selectable)
                    Row(children: [
                      Icon(Icons.calendar_month_outlined, size: 13, color: cs.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text('Asked: ${_day(l['applied'])}', style: t.bodySmall),
                    ]),
                ]),
              ),
              const SizedBox(width: 8),
              _statusPill(status[0].toUpperCase() + status.substring(1), tone),
            ]),
            if ('${l['reason']}'.isNotEmpty && !selectable)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(12)),
                child: Text('${l['reason']}', style: t.bodyMedium),
              ),
            if ('${l['notes']}'.isNotEmpty && !selectable) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Note: ${l['notes']}', style: t.bodySmall)),
            if (status == 'disbursed') ...[
              const SizedBox(height: 10),
              Builder(builder: (context) {
                final amount = _amt(l).toDouble();
                final paid = (l['paid'] as num).toDouble();
                final pct = amount <= 0 ? 0.0 : (paid / amount).clamp(0.0, 1.0);
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('Repaid ${naira(paid)} of ${naira(amount)}  ·  ${l['installments_paid']}/${l['installments']} instalments', style: t.bodySmall)),
                    Text('${(pct * 100).round()}%', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.green.shade700, fontSize: 12)),
                  ]),
                  const SizedBox(height: 6),
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: pct, minHeight: 8, color: Colors.green.shade600, backgroundColor: Colors.green.withValues(alpha: 0.15))),
                ]);
              }),
            ],
            if ((status == 'pending' && _isAdmin) || (status == 'approved' && !selectable) || status == 'disbursed') ...[
              const SizedBox(height: 10),
              Row(children: [
                if (status == 'pending' && _isAdmin) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade600, side: BorderSide(color: Colors.red.shade600)),
                      onPressed: _busy ? null : () => _review(l, 'declined'),
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: FilledButton.icon(onPressed: _busy ? null : () => _review(l, 'approved'), icon: const Icon(Icons.check, size: 18), label: const Text('Approve'))),
                ],
                if (status == 'approved' && !selectable) Expanded(child: FilledButton(onPressed: _busy ? null : () => _disburse(l), child: const Text('Pay out'))),
                if (status == 'disbursed') Expanded(child: OutlinedButton.icon(onPressed: () => _schedule(l), icon: const Icon(Icons.list_alt_outlined, size: 18), label: const Text('Repayment schedule'))),
              ]),
            ],
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final payout = widget.payoutMode;
    final selTotal = _loans.where((l) => _picked.contains(_i(l['id']))).fold<num>(0, (a, l) => a + _amt(l));
    final readyLoans = _loans.where((l) => l['status'] == 'approved').toList();
    final readyTotal = readyLoans.fold<num>(0, (a, l) => a + _amt(l));
    return Scaffold(
      bottomNavigationBar: (payout && _picked.isNotEmpty)
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                child: FilledButton.icon(
                  onPressed: _busy ? null : _payoutSelected,
                  icon: const Icon(Icons.credit_card),
                  label: Text('Pay out ${_picked.length} loan${_picked.length == 1 ? '' : 's'} (${naira(selTotal)})'),
                ),
              ),
            )
          : null,
      body: Column(children: [
        _loanHeader(context, payout ? 'Loan Payments' : 'Loans', payout ? 'Disburse approved loans' : 'Staff loan requests and disbursements', payout ? Icons.payments_outlined : Icons.account_balance_wallet_outlined),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
              if (_error != null) ErrorBox(_error!),
              if (_sessions.isNotEmpty) ...[
                Row(children: [
                  Expanded(
                    child: PickCard<int?>(
                      label: 'Session',
                      icon: Icons.calendar_month_outlined,
                      value: _sessionId,
                      items: _sessions.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
                      onChanged: (v) {
                        _sessionId = v;
                        final ts = _termsOfSession;
                        _termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
                        setState(() {});
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PickCard<int?>(
                      label: 'Term',
                      icon: Icons.layers_outlined,
                      value: _termId,
                      items: _termsOfSession.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
                      onChanged: (v) {
                        setState(() => _termId = v);
                        _load();
                      },
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                PickCard<String>(
                  label: 'Show',
                  icon: Icons.filter_list,
                  value: _filters.containsKey(_status) ? _status : _filters.keys.first,
                  items: _filters.entries.map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value))).toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      _status = v;
                      _picked.clear();
                    });
                    _load();
                  },
                ),
                const SizedBox(height: 12),
                if (payout && _status == 'approved')
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Ready to pay out:  ${naira(readyTotal)}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text('${readyLoans.length} approved loan${readyLoans.length == 1 ? '' : 's'}', style: t.bodySmall),
                    ]),
                  )
                else if (_stats.isNotEmpty)
                  Row(children: [
                    if (_isAdmin && !payout) ...[
                      _stat(context, Icons.schedule, Colors.orange.shade700, '${_stats['pending'] ?? 0}', 'Pending'),
                      const SizedBox(width: 8),
                    ],
                    _stat(context, Icons.check_circle_outline, Colors.green.shade700, naira((_stats['approved_amount'] ?? 0) as num), 'Approved'),
                    const SizedBox(width: 8),
                    _stat(context, Icons.account_balance_wallet_outlined, cs.primary, naira((_stats['disbursed_amount'] ?? 0) as num), 'Paid out'),
                    const SizedBox(width: 8),
                    _stat(context, Icons.replay, Colors.red.shade500, naira((_stats['repaid'] ?? 0) as num), 'Repaid'),
                  ]),
                const SizedBox(height: 12),
              ],
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _loans.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No loans here.'))),
              for (final l in _loans) _card(context, l),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _RepaymentsScreen extends ConsumerStatefulWidget {
  final int loanId;
  final String staff;
  final bool canRecord;
  const _RepaymentsScreen({required this.loanId, required this.staff, required this.canRecord});

  @override
  ConsumerState<_RepaymentsScreen> createState() => _RepaymentsScreenState();
}

class _RepaymentsScreenState extends ConsumerState<_RepaymentsScreen> {
  List<Map<String, dynamic>> _rows = [];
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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'loans/repayments', query: {'loan_id': widget.loanId}) as Map);
      _rows = _maps(d['repayments']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _record(Map<String, dynamic> r) async {
    final ok = await _confirm(context, 'Record payment', 'Record ${naira(r['amount'] as num)} as received from ${widget.staff} outside payroll? It will not be taken from salary again.');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final res = Map<String, dynamic>.from(await _ctrl.authed('POST', 'loans/record-payment', body: {'repayment_id': r['id'], 'amount': r['amount']}) as Map);
      if (mounted) _say(context, '${res['message'] ?? 'Recorded.'}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not record. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final total = _rows.fold<double>(0, (a, r) => a + (r['amount'] as num).toDouble());
    final paid = _rows.where((r) => r['status'] == 'paid').fold<double>(0, (a, r) => a + (r['amount'] as num).toDouble());
    final pct = total <= 0 ? 0.0 : (paid / total).clamp(0.0, 1.0);
    final paidCount = _rows.where((r) => r['status'] == 'paid').length;
    return Scaffold(
      body: Column(children: [
        _loanHeader(context, widget.staff, 'Repayment schedule', Icons.list_alt_outlined),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No schedule found. It is created when the loan is paid out.'))),
              if (_rows.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: cs.primary.withValues(alpha: 0.12),
                        child: Text(_ini(widget.staff), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 15)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(widget.staff, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                          Text('${naira(total)}  ·  $paidCount/${_rows.length} instalment${_rows.length == 1 ? '' : 's'}', style: t.bodySmall),
                        ]),
                      ),
                      _statusPill('Disbursed', Colors.green.shade700),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: Text('Repaid: ${naira(paid)} of ${naira(total)}', style: const TextStyle(fontWeight: FontWeight.w700))),
                      Text('${(pct * 100).round()}%', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.green.shade700)),
                    ]),
                    const SizedBox(height: 6),
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: pct, minHeight: 10, color: Colors.green.shade600, backgroundColor: Colors.green.withValues(alpha: 0.15))),
                  ]),
                ),
                const SizedBox(height: 16),
                Text('Schedule (${_rows.length})', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
              ],
              for (final r in _rows)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                  child: Row(children: [
                    Icon(r['status'] == 'paid' ? Icons.check_circle : Icons.radio_button_unchecked, color: r['status'] == 'paid' ? Colors.green.shade600 : cs.outline, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(naira(r['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text('Due: ${_day(r['due_date'])}', style: t.bodySmall),
                        if (r['status'] == 'paid') Text('Paid: ${_day(r['payment_date'])}', style: t.bodySmall),
                      ]),
                    ),
                    if (r['status'] == 'paid')
                      _statusPill('Paid', Colors.green.shade700)
                    else if (widget.canRecord)
                      OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(96, 40)), onPressed: _busy ? null : () => _record(r), child: const Text('Mark paid'))
                    else
                      _statusPill('Pending', Colors.orange.shade800),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
