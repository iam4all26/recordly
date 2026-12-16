import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'loans_screens.dart';
import 'payroll_screens.dart';
import 'salary_screen.dart';
import 'settings_payroll_screen.dart';
import 'staff_pay_screens.dart';
import 'widgets.dart';

/// Payroll home: shortcuts to run payroll, deduction rules and salaries, with this term's loan figures.
class PayrollHubScreen extends ConsumerStatefulWidget {
  const PayrollHubScreen({super.key});

  @override
  ConsumerState<PayrollHubScreen> createState() => _PayrollHubScreenState();
}

class _PayrollHubScreenState extends ConsumerState<PayrollHubScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _stats = {};
  String _termLabel = '';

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
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'loans') as Map);
      _stats = Map<String, dynamic>.from((d['stats'] as Map?) ?? const {});
      final sid = (d['current_session_id'] as num?)?.toInt();
      final tid = (d['current_term_id'] as num?)?.toInt();
      String sName = '', tName = '';
      for (final s in (d['sessions'] as List?) ?? const []) {
        if ((s['id'] as num).toInt() == sid) sName = '${s['name']}';
      }
      for (final t in (d['terms'] as List?) ?? const []) {
        if ((t['id'] as num).toInt() == tid) tName = '${t['name']}';
      }
      _termLabel = tName.isEmpty ? 'Current term' : '$tName${sName.isEmpty ? '' : '  ·  $sName'}';
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _open(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w)).then((_) => _load());

  Widget _quick(ColorScheme cs, IconData icon, String label, Widget Function() to) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _open(to()),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: Column(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: cs.primary),
              ),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );

  Widget _stat(ColorScheme cs, IconData icon, Color c, String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Icon(icon, color: c, size: 22),
            const SizedBox(height: 6),
            FittedBox(fit: BoxFit.scaleDown, child: Text(_loading ? '-' : value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
            const SizedBox(height: 2),
            Text(label, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant)),
          ]),
        ),
      );

  Widget _row(ColorScheme cs, IconData icon, String title, String sub, Widget Function() to) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _open(to()),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: cs.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(sub, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                ]),
              ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    num n(String k) => (_stats[k] as num?) ?? 0;
    return Scaffold(
      body: Column(children: [
        CurvedHeader(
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
                    Text('Payroll', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                    Text('Manage salaries, deductions and payroll', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 12)],
              Row(children: [
                _quick(cs, Icons.play_circle_outline, 'Run payroll', () => const PayrollScreen()),
                const SizedBox(width: 10),
                _quick(cs, Icons.rule, 'Deduction rules', () => const SettingsPayrollScreen()),
                const SizedBox(width: 10),
                _quick(cs, Icons.layers_outlined, 'Salary levels', () => const SalaryScreen()),
              ]),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                ),
                child: Row(children: [
                  Icon(Icons.calendar_month_outlined, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_termLabel.isEmpty ? 'This term' : _termLabel, style: const TextStyle(fontWeight: FontWeight.w700))),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                _stat(cs, Icons.schedule, Colors.orange.shade700, '${n('pending')}', 'Pending loans'),
                const SizedBox(width: 8),
                _stat(cs, Icons.check_circle_outline, Colors.green.shade700, naira(n('approved_amount')), 'Approved (not paid)'),
                const SizedBox(width: 8),
                _stat(cs, Icons.account_balance_wallet_outlined, cs.primary, naira(n('disbursed_amount')), 'Paid out (${n('active').toInt()} loans)'),
                const SizedBox(width: 8),
                _stat(cs, Icons.replay, Colors.blue.shade600, naira(n('repaid')), 'Repaid so far'),
              ]),
              const SizedBox(height: 16),
              _row(cs, Icons.person_outline, 'Run payroll', 'Calculate and create salaries', () => const PayrollScreen()),
              _row(cs, Icons.payments_outlined, 'Deductions', 'Late, absent and misconduct rules', () => const SettingsPayrollScreen()),
              _row(cs, Icons.remove_circle_outline, 'Manual deductions', 'One-off deductions for staff', () => const ManualDeductionsScreen()),
              _row(cs, Icons.handshake_outlined, 'Loans', 'Staff loan requests and repayments', () => const LoansScreen()),
            ]),
          ),
        ),
      ]),
    );
  }
}
