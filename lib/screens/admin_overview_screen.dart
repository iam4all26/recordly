import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'admin_leaves_screen.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

class AdminOverviewScreen extends ConsumerStatefulWidget {
  const AdminOverviewScreen({super.key});

  @override
  ConsumerState<AdminOverviewScreen> createState() => _AdminOverviewScreenState();
}

class _AdminOverviewScreenState extends ConsumerState<AdminOverviewScreen> {
  Map<String, dynamic>? _d;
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
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'admin/summary') as Map);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Widget _stat(BuildContext c, String label, String value, IconData icon) {
    final cs = Theme.of(c).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: cs.primary),
          const SizedBox(height: 8),
          Text(value, style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          Text(label, style: Theme.of(c).textTheme.bodySmall),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    Widget body;
    if (_loading && d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = ListView(padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        if (d != null) ...[
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.5,
            children: [
              _stat(context, 'Active students', '${d['students']}', Icons.groups),
              _stat(context, 'Teachers', '${d['teachers']}', Icons.school),
              _stat(context, 'Present today (${d['attendance_pct']}%)', '${d['present_today']}', Icons.fact_check),
              _stat(context, 'Collected today', naira(d['income_today'] as num), Icons.payments),
              _stat(context, 'Graduated', '${d['graduated']}', Icons.workspace_premium),
              _stat(context, 'Scholarship', '${d['scholarship']}', Icons.card_giftcard),
            ],
          ),
          const SizedBox(height: 16),
          Text('Needs your attention', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Card(
            child: ListTile(
              leading: const Icon(Icons.beach_access),
              title: const Text('Pending leave requests'),
              trailing: Text('${d['pending_leaves']}'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminLeavesScreen())),
            ),
          ),
          Card(child: ListTile(leading: const Icon(Icons.person_add), title: const Text('Pending admissions'), trailing: Text('${d['pending_admissions']}'))),
          Card(child: ListTile(leading: const Icon(Icons.request_quote), title: const Text('Pending staff loans'), trailing: Text('${d['pending_loans']}'))),
        ],
      ]);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('School overview')),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}
