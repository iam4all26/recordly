import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'settings_sessions_screen.dart';

/// Term status for the administrator: tells whether the current term has already ended.
final termStatusProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  final d = await ref.read(appProvider.notifier).authed('GET', 'academics/term-status');
  return Map<String, dynamic>.from(d as Map);
});

bool _termDialogShown = false;

/// Persistent reminder on the admin home screen while the current term is past its end date.
class TermOverdueBanner extends ConsumerWidget {
  const TermOverdueBanner({super.key});

  Future<void> _openSessions(BuildContext context, WidgetRef ref) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsSessionsScreen()));
    ref.invalidate(termStatusProvider);
  }

  String _ago(int days) => days <= 0 ? 'today' : (days == 1 ? '1 day ago' : '$days days ago');

  void _dialog(BuildContext context, WidgetRef ref, Map<String, dynamic> d) {
    final next = d['next'] is Map ? Map<String, dynamic>.from(d['next'] as Map) : null;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.event_busy_rounded, size: 36),
        title: const Text('The current term has ended'),
        content: Text(
          '${d['term']} (${d['session']}) ended on ${d['end_date']}, ${_ago((d['days_over'] as num?)?.toInt() ?? 0)}. '
          'The app is still working in that term. Change to the new term so that scores, fees and attendance go to the right period.'
          '${next != null ? '\n\nNext term set up: ${next['term']} (${next['session']}), starting ${next['start_date']}.' : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Later')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () {
              Navigator.pop(ctx);
              _openSessions(context, ref);
            },
            child: const Text('Change term'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<Map<String, dynamic>>>(termStatusProvider, (prev, next) {
      final d = next.valueOrNull;
      if (d != null && d['overdue'] == true && !_termDialogShown) {
        _termDialogShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) _dialog(context, ref, d);
        });
      }
    });
    final d = ref.watch(termStatusProvider).valueOrNull;
    if (d == null || d['overdue'] != true) return const SizedBox.shrink();
    final next = d['next'] is Map ? Map<String, dynamic>.from(d['next'] as Map) : null;
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.errorContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.event_busy_rounded, color: cs.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'The current term is over. ${d['term']} (${d['session']}) ended on ${d['end_date']}, '
              '${_ago((d['days_over'] as num?)?.toInt() ?? 0)}.'
              '${next != null ? ' Next: ${next['term']} (${next['session']}).' : ''}',
              style: TextStyle(color: cs.onErrorContainer, fontWeight: FontWeight.w600, height: 1.35),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 42), backgroundColor: cs.error, foregroundColor: cs.onError),
            onPressed: () => _openSessions(context, ref),
            child: const Text('Change term'),
          ),
        ),
      ]),
    );
  }
}
