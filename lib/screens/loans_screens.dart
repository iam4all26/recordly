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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.payoutMode ? 'Loan payments' : 'Loans')),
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
            const SizedBox(height: 12),
            PickField<String>(
              value: _filters.containsKey(_status) ? _status : _filters.keys.first,
              decoration: const InputDecoration(labelText: 'Show'),
              items: _filters.entries.map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) {
                if (v == null) return;
                setState(() => _status = v);
                _load();
              },
            ),
            const SizedBox(height: 14),
            if (_stats.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (_isAdmin) Text('${_stats['pending'] ?? 0} waiting for a decision', style: t.bodyMedium),
                    Text('Approved, not yet paid out: ${naira((_stats['approved_amount'] ?? 0) as num)}', style: t.bodyMedium),
                    Text('Paid out: ${naira((_stats['disbursed_amount'] ?? 0) as num)} (${_stats['active'] ?? 0} loans)', style: t.bodyMedium),
                    Text('Repaid so far: ${naira((_stats['repaid'] ?? 0) as num)}', style: t.bodyMedium),
                  ]),
                ),
              ),
            const SizedBox(height: 8),
          ],
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _loans.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No loans here.'))),
          for (final l in _loans)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${l['staff']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                      Text('${l['status']}'.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _statusColor('${l['status']}'))),
                    ]),
                    const SizedBox(height: 2),
                    Text('${naira(l['amount'] as num)} · repaid ${l['plan'] == 'monthly' ? 'in one amount next salary' : 'over the term'}', style: t.bodyMedium),
                    Text('Asked ${_day(l['applied'])}', style: t.bodySmall),
                    if ('${l['reason']}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${l['reason']}')),
                    if ('${l['notes']}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Note: ${l['notes']}', style: t.bodySmall)),
                    if (l['status'] == 'disbursed') ...[
                      const SizedBox(height: 6),
                      Text('Repaid ${naira(l['paid'] as num)} of ${naira(l['amount'] as num)} · ${l['installments_paid']}/${l['installments']} installments', style: t.bodySmall),
                    ],
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      if (l['status'] == 'pending' && _isAdmin) ...[
                        FilledButton(onPressed: _busy ? null : () => _review(l, 'approved'), child: const Text('Approve')),
                        OutlinedButton(onPressed: _busy ? null : () => _review(l, 'declined'), child: const Text('Decline')),
                      ],
                      if (l['status'] == 'approved') FilledButton(onPressed: _busy ? null : () => _disburse(l), child: const Text('Pay out')),
                      if (l['status'] == 'disbursed') OutlinedButton(onPressed: () => _schedule(l), child: const Text('Repayment schedule')),
                    ]),
                  ]),
                ),
              ),
            ),
        ]),
      ),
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
    return Scaffold(
      appBar: AppBar(title: Text('${widget.staff} · schedule')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No schedule found. It is created when the loan is paid out.'))),
          for (final r in _rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  title: Text(naira(r['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('Due ${_day(r['due_date'])}${r['status'] == 'paid' ? ' · paid ${_day(r['payment_date'])}' : ''}'),
                  trailing: r['status'] == 'paid'
                      ? Text('PAID', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.green.shade700, fontSize: 12))
                      : (widget.canRecord
                          ? OutlinedButton(onPressed: _busy ? null : () => _record(r), child: const Text('Mark paid'))
                          : Text('PENDING', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.orange.shade800, fontSize: 12))),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
