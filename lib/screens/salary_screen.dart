import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'settings_payroll_screen.dart';
import 'staff_pay_screens.dart';
import 'widgets.dart';

/// Salaries hub: Overview, Salary levels and Staff salaries in one screen.
class SalaryScreen extends ConsumerStatefulWidget {
  const SalaryScreen({super.key});

  @override
  ConsumerState<SalaryScreen> createState() => _SalaryScreenState();
}

class _SalaryScreenState extends ConsumerState<SalaryScreen> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this)..addListener(() => setState(() {}));
  bool _loading = true, _busy = false;
  String? _error;
  int _staff = 0, _levels = 0, _unassigned = 0;
  double _base = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'salaries') as Map);
      final rows = ((d['salaries'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final un = (d['unassigned_staff'] as List?) ?? const [];
      var base = 0.0;
      for (final r in rows) {
        final ms = ((r['months'] as List?) ?? const []).whereType<num>().toList();
        if (ms.isNotEmpty) base += ms.reduce((a, b) => a + b) / ms.length;
      }
      _staff = rows.length + un.length;
      _unassigned = un.length;
      _levels = ((d['levels'] as List?) ?? const []).length;
      _base = base;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _sync() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: Icon(Icons.sync, color: Theme.of(context).colorScheme.primary, size: 32),
        title: const Text('Sync current term?', textAlign: TextAlign.center),
        content: const Text('This sets the current term\'s salaries to each person\'s current salary level amount. Amounts that differ will be replaced.', textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sync now')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'salaries/sync', body: {}) as Map);
      if (mounted) _say('${r['message'] ?? 'Done.'}');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
    } catch (_) {
      if (mounted) _say('Could not complete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _tile(ColorScheme cs, String label, String value, IconData icon, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: c, size: 20),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(_loading ? '-' : value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            Text(label, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ]),
        ),
      );

  Widget _action(ColorScheme cs, IconData icon, String title, String sub, VoidCallback? onTap) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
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

  Widget _overview(ColorScheme cs) => RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 12)],
          Row(children: [
            _tile(cs, 'Staff', '$_staff', Icons.groups_outlined, cs.primary),
            const SizedBox(width: 10),
            _tile(cs, 'Salary levels', '$_levels', Icons.layers_outlined, const Color(0xFFE08A00)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _tile(cs, 'Total base (monthly)', naira(_base), Icons.payments_outlined, const Color(0xFF1E9E5A)),
            const SizedBox(width: 10),
            _tile(cs, 'Without salary', '$_unassigned', Icons.person_off_outlined, cs.error),
          ]),
          const SizedBox(height: 18),
          Text('Quick actions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface)),
          const SizedBox(height: 10),
          _action(cs, Icons.person_add_alt_1_outlined, 'Assign salaries', 'Give staff a salary level for the term', () => _tab.animateTo(2)),
          _action(cs, Icons.layers_outlined, 'Salary levels', 'Add or edit levels and base amounts', () => _tab.animateTo(1)),
          _action(cs, Icons.sync, 'Sync current term', 'Match salaries to each level amount', _busy ? null : _sync),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const labels = ['Overview', 'Salary levels', 'Staff salaries'];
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
                    Text('Salaries', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                    Text('Levels and staff salaries', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.payments_outlined, color: Colors.white),
                ),
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _tab.animateTo(i),
                  child: Container(
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _tab.index == i ? cs.primary : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _tab.index == i ? cs.onPrimary : cs.onSurface)),
                  ),
                ),
              ),
            ],
          ]),
        ),
        Expanded(
          child: TabBarView(controller: _tab, children: [
            _overview(cs),
            const SettingsPayrollScreen(mode: PayrollRulesMode.levels, embedded: true),
            const StaffSalariesScreen(embedded: true),
          ]),
        ),
      ]),
    );
  }
}
