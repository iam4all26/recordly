import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'rk_kit.dart' show RkHeader, RkCard, RkPill, RkTile, RkEmpty, RkInfo;
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// A student's extra charges besides tuition: hostel, transport, store purchases still owed and library fines (website student/my_bills.php).
class StudentBillScreen extends ConsumerStatefulWidget {
  const StudentBillScreen({super.key});

  @override
  ConsumerState<StudentBillScreen> createState() => _StudentBillScreenState();
}

class _StudentBillScreenState extends ConsumerState<StudentBillScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  String? _error;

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
      _d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'student/bill') as Map);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final items = (_d?['items'] as List? ?? const []).whereType<Map>().toList();
    final hostel = _d?['hostel'] is Map ? Map<String, dynamic>.from(_d!['hostel'] as Map) : null;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          const RkHeader('Extra charges', subtitle: 'Besides school fees'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: _loading
                ? const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                : _error != null
                    ? ErrorBox(_error!)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (hostel != null) ...[
                          RkInfo('My hostel: ${hostel['name']}, room ${hostel['room']}', icon: Icons.bed),
                          const SizedBox(height: 12),
                        ],
                        if (items.isEmpty) const RkEmpty('You have no extra charges or fines.', icon: Icons.check_circle_outline),
                        for (final i in items)
                          RkCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Row(children: [
                              RkTile(i['type'] == 'Fine' ? Icons.warning_amber_rounded : Icons.receipt, color: i['type'] == 'Fine' ? cs.error : accentAt(1)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${i['desc']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 4),
                                  RkPill('${i['type']}', i['type'] == 'Fine' ? cs.error : cs.primary),
                                ]),
                              ),
                              Text(naira(_n(i['amount'])), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                            ]),
                          ),
                        if (items.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          RkCard(
                            padding: const EdgeInsets.all(16),
                            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                              Text('Total due', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                              Text(naira(_n(_d!['total_due'])), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.error)),
                            ]),
                          ),
                          const SizedBox(height: 12),
                          const RkInfo('Please clear these items at the school bursary.', icon: Icons.info_outline),
                        ],
                      ]),
          ),
        ]),
      ),
    );
  }
}
