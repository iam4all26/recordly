import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

Color _statusColor(String s) {
  switch (s) {
    case 'approved':
      return Colors.green.shade600;
    case 'disbursed':
      return Colors.purple.shade600;
    case 'declined':
      return Colors.red.shade600;
    default:
      return Colors.orange.shade700;
  }
}

String _statusLabel(String s) {
  switch (s) {
    case 'approved':
      return 'Approved';
    case 'disbursed':
      return 'Paid out';
    case 'declined':
      return 'Declined';
    default:
      return 'Pending';
  }
}

String _date(dynamic v) {
  final s = '${v ?? ''}';
  if (s.length < 10) return s;
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final mo = int.tryParse(s.substring(5, 7)) ?? 1;
  return '${int.tryParse(s.substring(8, 10)) ?? 0} ${m[(mo - 1).clamp(0, 11)]} ${s.substring(0, 4)}';
}

/// A staff member's own loans: history, repayment progress and a simple application form.
class MyLoansScreen extends ConsumerStatefulWidget {
  const MyLoansScreen({super.key});

  @override
  ConsumerState<MyLoansScreen> createState() => _MyLoansScreenState();
}

class _MyLoansScreenState extends ConsumerState<MyLoansScreen> {
  Map<String, dynamic> _d = {};
  List<Map<String, dynamic>> _loans = [];
  bool _loading = true;
  String? _error;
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
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('me/loans', query: {if (_sid != null) 'session_id': _sid, if (_tid != null) 'term_id': _tid}) as Map);
      _d = d;
      _sessions = ((d['sessions'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _terms = ((d['terms'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _sid = (d['session_id'] as num?)?.toInt();
      _tid = (d['term_id'] as num?)?.toInt();
      _loans = ((d['loans'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _apply() async {
    final msg = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ApplyForm(limit: (_d['limit'] as num?)?.toDouble() ?? 0, months: (_d['term_months'] as num?)?.toInt() ?? 3),
    );
    if (msg == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
    await _load();
  }

  Widget _header(BuildContext context) {
    return CurvedHeader(
      padding: const EdgeInsets.fromLTRB(12, 0, 16, 30),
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
                Text('My Loans', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                Text('View and track your loan applications', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.account_balance_wallet_outlined, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, {required Widget child, Color? color}) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color ?? cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: color == null ? Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)) : null,
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final canApply = _d['can_apply'] == true;
    final reason = '${_d['blocked_reason'] ?? ''}';
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    double pending = 0;
    for (final l in _loans) {
      if ('${l['status']}' == 'approved') pending += (l['amount'] as num).toDouble();
    }
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: (_loading || _error != null || !canApply)
          ? null
          : FloatingActionButton.extended(onPressed: _apply, icon: const Icon(Icons.add), label: const Text('Apply for a Loan')),
      body: Column(children: [
        _header(context),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              children: [
                PeriodBar(
                  sessions: _sessions,
                  terms: _terms,
                  sessionId: _sid,
                  termId: _tid,
                  onChanged: (sid, tid) {
                    _sid = sid;
                    _tid = tid;
                    _load();
                  },
                ),
                if (_sessions.isNotEmpty) const SizedBox(height: 12),
                if (_loading)
                  const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
                else if (_error != null)
                  ErrorBox(_error!)
                else ...[
                  if ((_d['limit'] as num? ?? 0) > 0)
                    _panel(
                      context,
                      child: Row(children: [
                        ColorTile(Icons.account_balance_wallet_outlined, color: cs.primary, size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Your borrowing limit', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                            const SizedBox(height: 2),
                            Text('${_d['session'] ?? ''}  |  ${_d['term'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          ]),
                        ),
                        Container(width: 1, height: 38, color: cs.outlineVariant),
                        const SizedBox(width: 12),
                        Text(naira(_d['limit'] as num), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: cs.primary)),
                      ]),
                    ),
                  if (pending > 0)
                    _panel(
                      context,
                      color: cs.primary.withValues(alpha: 0.10),
                      child: Row(children: [
                        ColorTile(Icons.hourglass_bottom_rounded, color: cs.primary, size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text.rich(TextSpan(style: tt.bodyMedium?.copyWith(height: 1.35), children: [
                            const TextSpan(text: 'You have an Approved loan application of '),
                            TextSpan(text: naira(pending), style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
                            const TextSpan(text: ' that is still being processed.'),
                          ])),
                        ),
                      ]),
                    )
                  else if (!canApply && reason.isNotEmpty)
                    _panel(
                      context,
                      color: cs.secondaryContainer,
                      child: Row(children: [
                        Icon(Icons.info_outline, color: cs.onSecondaryContainer),
                        const SizedBox(width: 12),
                        Expanded(child: Text(reason, style: TextStyle(color: cs.onSecondaryContainer))),
                      ]),
                    ),
                  if (_loans.isEmpty)
                    const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: Text('You have no loans in this term.')))
                  else
                    for (final l in _loans) Padding(padding: const EdgeInsets.only(bottom: 12), child: _LoanCard(l)),
                ],
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

class _LoanCard extends ConsumerStatefulWidget {
  final Map<String, dynamic> l;
  const _LoanCard(this.l);

  @override
  ConsumerState<_LoanCard> createState() => _LoanCardState();
}

class _LoanCardState extends ConsumerState<_LoanCard> {
  bool _open = false, _busy = false;
  List<Map<String, dynamic>>? _rows;
  String? _err;

  Future<void> _toggle() async {
    setState(() => _open = !_open);
    if (!_open || _rows != null) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'me/loans/schedule', query: {'loan_id': widget.l['id']}) as Map);
      _rows = ((d['repayments'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on ApiException catch (e) {
      _err = e.message;
    } catch (_) {
      _err = 'Could not load the schedule.';
    }
    if (mounted) setState(() => _busy = false);
  }

  IconData _icon(String status) {
    switch (status) {
      case 'approved':
        return Icons.verified_outlined;
      case 'disbursed':
        return Icons.savings_outlined;
      case 'declined':
        return Icons.payments_outlined;
      default:
        return Icons.schedule;
    }
  }

  IconData _chipIcon(String status) {
    switch (status) {
      case 'approved':
      case 'disbursed':
        return Icons.check;
      case 'declined':
        return Icons.close;
      default:
        return Icons.schedule;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.l;
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final status = '${l['status']}';
    final color = status == 'disbursed' ? cs.primary : _statusColor(status);
    final amount = (l['amount'] as num).toDouble();
    final paid = (l['paid'] as num).toDouble();
    final pct = amount > 0 ? (paid / amount).clamp(0.0, 1.0) : 0.0;
    final notes = '${l['notes'] ?? ''}'.trim();
    final canOpen = status == 'disbursed' || status == 'approved';
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(color: cs.surface, border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)), borderRadius: BorderRadius.circular(20)),
        child: Stack(children: [
          Positioned(left: 0, top: 0, bottom: 0, child: Container(width: 4, color: color)),
          InkWell(
            onTap: canOpen ? _toggle : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ColorTile(_icon(status), color: color, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(naira(amount), style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(_chipIcon(status), size: 14, color: color),
                            const SizedBox(width: 4),
                            Text(_statusLabel(status), style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
                          ]),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Wrap(spacing: 12, runSpacing: 4, children: [
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.calendar_today_outlined, size: 14, color: cs.primary),
                          const SizedBox(width: 5),
                          Text('Applied ${_date(l['applied'])}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        ]),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.layers_outlined, size: 14, color: cs.primary),
                          const SizedBox(width: 5),
                          Text('${l['term']} ${l['session']}'.trim(), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        ]),
                      ]),
                    ]),
                  ),
                ]),
                if (('${l['reason']}').isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(width: 3, height: 20, margin: const EdgeInsets.only(right: 10, top: 1), decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2))),
                    Expanded(child: Text('${l['reason']}', style: tt.bodyMedium)),
                  ]),
                ],
                if (status == 'disbursed') ...[
                  const SizedBox(height: 14),
                  ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: pct, minHeight: 8)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 14, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('Repaid ${naira(paid)} of ${naira(amount)}', style: tt.bodySmall),
                    Text.rich(TextSpan(style: tt.bodySmall, children: [
                      const TextSpan(text: 'Balance '),
                      TextSpan(
                        text: naira((amount - paid).clamp(0, double.infinity)),
                        style: TextStyle(fontWeight: FontWeight.w800, color: amount - paid <= 0 ? Colors.green.shade700 : cs.error),
                      ),
                    ])),
                  ]),
                ],
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Note from the school: $notes', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ],
                if (canOpen) ...[
                  const SizedBox(height: 10),
                  Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), shape: BoxShape.circle),
                      child: Icon(_open ? Icons.expand_less : Icons.expand_more, size: 20, color: cs.primary),
                    ),
                    const SizedBox(width: 10),
                    Text(_open ? 'Hide repayments' : (status == 'approved' ? 'Repayments' : 'View repayments'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
                  ]),
                ],
                if (_open) ...[
                  const SizedBox(height: 8),
                  if (_busy)
                    const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 2)))
                  else if (_err != null)
                    Text(_err!, style: TextStyle(color: cs.error))
                  else if ((_rows ?? const []).isEmpty)
                    Text('No repayment schedule yet.', style: tt.bodySmall)
                  else
                    for (final r in _rows!)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(naira((r['amount'] as num))),
                        subtitle: Text('Due ${_date(r['due'])}'),
                        trailing: Text(r['status'] == 'paid' ? 'Paid' : 'Unpaid',
                            style: TextStyle(fontWeight: FontWeight.w700, color: r['status'] == 'paid' ? Colors.green.shade700 : Colors.orange.shade800)),
                      ),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ApplyForm extends ConsumerStatefulWidget {
  final double limit;
  final int months;
  const _ApplyForm({required this.limit, required this.months});

  @override
  ConsumerState<_ApplyForm> createState() => _ApplyFormState();
}

class _ApplyFormState extends ConsumerState<_ApplyForm> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  String _type = 'monthly';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount < 1000) return setState(() => _error = 'Please enter a valid amount (minimum ₦1,000).');
    if (amount > widget.limit) return setState(() => _error = 'The amount is above your limit of ${naira(widget.limit)}.');
    if (_reason.text.trim().isEmpty) return setState(() => _error = 'Please give a reason for the loan.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'me/loans/apply', body: {
        'amount': amount,
        'reason': _reason.text.trim(),
        'repayment_type': _type,
      });
      if (!mounted) return;
      Navigator.of(context).pop((d is Map ? d['message'] : null)?.toString() ?? 'Application submitted.');
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not submit. Check your connection and try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Apply for a loan', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('You can borrow up to ${naira(widget.limit)}.', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 14),
          if (_error != null) ErrorBox(_error!),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            decoration: const InputDecoration(labelText: 'Amount (₦)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            maxLength: 500,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Reason for the loan'),
          ),
          const SizedBox(height: 4),
          PickField<String>(
            value: _type,
            decoration: const InputDecoration(labelText: 'How do you want to repay?'),
            items: [
              const DropdownMenuItem(value: 'monthly', child: Text('Monthly: one deduction from next salary')),
              DropdownMenuItem(value: 'termly', child: Text('Termly: spread over ${widget.months} months')),
            ],
            onChanged: (v) => setState(() => _type = v ?? 'monthly'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Submit application'),
            ),
          ),
        ]),
      ),
    );
  }
}
