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

  Widget _attendanceCard(BuildContext c, Map<String, dynamic> d) {
    final cs = Theme.of(c).colorScheme;
    final t = Theme.of(c).textTheme;
    final pct = (d['attendance_pct'] is num) ? (d['attendance_pct'] as num).toDouble() : 0.0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          SizedBox(
            width: 72,
            height: 72,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox(
                width: 72,
                height: 72,
                child: CircularProgressIndicator(
                  value: (pct / 100).clamp(0.0, 1.0),
                  strokeWidth: 8,
                  backgroundColor: cs.primaryContainer,
                ),
              ),
              Text('${pct.toInt()}%', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Present today', style: t.labelLarge),
              const SizedBox(height: 2),
              Text('${d['present_today']} students',
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text('out of ${d['students']} active', style: t.bodySmall),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _attention(BuildContext c, IconData icon, Color color, String label, dynamic count, {VoidCallback? onTap}) {
    final cs = Theme.of(c).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          leading: AccentIcon(icon, color: color, size: 40),
          title: Text(label),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(20)),
            child: Text('$count',
                style: TextStyle(fontWeight: FontWeight.w800, color: cs.onPrimaryContainer)),
          ),
          onTap: onTap,
        ),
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
      body = ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 12)],
        if (d != null) ...[
          _attendanceCard(context, d),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.1,
            children: [
              StatTile(icon: Icons.groups, label: 'Active students', value: '${d['students']}', color: accentAt(0)),
              StatTile(icon: Icons.school, label: 'Teachers', value: '${d['teachers']}', color: accentAt(3)),
              StatTile(icon: Icons.payments, label: 'Collected today', value: naira(d['income_today'] as num), color: accentAt(2)),
              StatTile(icon: Icons.workspace_premium, label: 'Graduated', value: '${d['graduated']}', color: accentAt(1)),
              StatTile(icon: Icons.card_giftcard, label: 'Scholarship', value: '${d['scholarship']}', color: accentAt(5)),
            ],
          ),
          const SectionTitle('Needs your attention'),
          _attention(context, Icons.beach_access, accentAt(2), 'Pending leave requests', d['pending_leaves'],
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminLeavesScreen()))),
          _attention(context, Icons.person_add, accentAt(0), 'Pending admissions', d['pending_admissions']),
          _attention(context, Icons.request_quote, accentAt(3), 'Pending staff loans', d['pending_loans']),
        ],
      ]);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('School overview')),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}
