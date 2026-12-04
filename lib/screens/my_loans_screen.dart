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
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('me/loans') as Map);
      _d = d;
      _loans = ((d['loans'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _apply() async {
    final msg = await showModalBottomSheet<String>(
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

  @override
  Widget build(BuildContext context) {
    final canApply = _d['can_apply'] == true;
    final reason = '${_d['blocked_reason'] ?? ''}';
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('My loans')),
      floatingActionButton: (_loading || _error != null || !canApply)
          ? null
          : FloatingActionButton.extended(onPressed: _apply, icon: const Icon(Icons.add), label: const Text('Apply for a loan')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              ErrorBox(_error!)
            else ...[
              if ((_d['limit'] as num? ?? 0) > 0)
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: const Icon(Icons.savings_outlined),
                    title: const Text('Your borrowing limit'),
                    subtitle: Text('${_d['session'] ?? ''}  |  ${_d['term'] ?? ''}'),
                    trailing: Text(naira((_d['limit'] as num)), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              if (!canApply && reason.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(12)),
                  child: Text(reason, style: TextStyle(color: cs.onSecondaryContainer)),
                ),
              if (_loans.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: Text('You have not applied for any loan yet.')))
              else
                for (final l in _loans) Padding(padding: const EdgeInsets.only(bottom: 12), child: _LoanCard(l)),
            ],
          ],
        ),
      ),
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

  @override
  Widget build(BuildContext context) {
    final l = widget.l;
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final status = '${l['status']}';
    final amount = (l['amount'] as num).toDouble();
    final paid = (l['paid'] as num).toDouble();
    final pct = amount > 0 ? (paid / amount).clamp(0.0, 1.0) : 0.0;
    final notes = '${l['notes'] ?? ''}'.trim();
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _toggle,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(naira(amount), style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: _statusColor(status).withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
                child: Text(_statusLabel(status), style: TextStyle(color: _statusColor(status), fontWeight: FontWeight.w700, fontSize: 12)),
              ),
            ]),
            const SizedBox(height: 4),
            Text('Applied ${_date(l['applied'])}  |  ${l['term']} ${l['session']}'.trim(), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            if (('${l['reason']}').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('${l['reason']}', style: tt.bodyMedium),
            ],
            if (status == 'disbursed') ...[
              const SizedBox(height: 12),
              ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: pct, minHeight: 8)),
              const SizedBox(height: 6),
              Text('Repaid ${naira(paid)} of ${naira(amount)}  |  Balance ${naira((amount - paid).clamp(0, double.infinity))}', style: tt.bodySmall),
            ],
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Note from the school: $notes', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ],
            if (status == 'disbursed' || status == 'approved') ...[
              const SizedBox(height: 8),
              Row(children: [
                Icon(_open ? Icons.expand_less : Icons.expand_more, size: 20, color: cs.primary),
                const SizedBox(width: 4),
                Text(_open ? 'Hide repayments' : 'View repayments', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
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
