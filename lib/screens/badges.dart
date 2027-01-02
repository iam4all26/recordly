import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';

/// Red counters (GET badges). Admin: work waiting per hub and per page. Other staff: answers not looked at yet.
final badgesProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  try {
    final d = await ref.read(appProvider.notifier).authed('GET', 'badges');
    return Map<String, dynamic>.from(d as Map);
  } catch (_) {
    return <String, dynamic>{};
  }
});

int _count(Map<String, dynamic>? d, String group, String name) {
  final g = d?[group];
  if (g is Map && g[name] is num) return (g[name] as num).toInt();
  return 0;
}

/// Shows a red number on the top-right corner of [child] when [name] has something waiting in [group] ('hubs' or 'items').
class BadgeFor extends ConsumerWidget {
  final String group;
  final String name;
  final Widget child;
  const BadgeFor({super.key, required this.group, required this.name, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = _count(ref.watch(badgesProvider).valueOrNull, group, name);
    if (n <= 0) return child;
    return Stack(clipBehavior: Clip.none, children: [
      child,
      Positioned(
        top: -4,
        right: -2,
        child: IgnorePointer(
          child: Container(
            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.red.shade600, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
            child: Text(n > 99 ? '99+' : '$n', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, height: 1.1)),
          ),
        ),
      ),
    ]);
  }
}

/// Staff: opening the page counts as seeing the answers. Which page maps to which kind is decided here.
const _seenKinds = {'Submit questions': 'questions', 'My leave': 'leave', 'My loans': 'loans'};

Future<void> markBadgeSeen(BuildContext context, String label) async {
  final kind = _seenKinds[label];
  if (kind == null) return;
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    await container.read(appProvider.notifier).authed('POST', 'badges/seen', body: {'kind': kind});
  } catch (_) {}
  container.invalidate(badgesProvider);
}

/// Call after a page was closed so the counters are read again.
void refreshBadges(BuildContext context) {
  try {
    ProviderScope.containerOf(context, listen: false).invalidate(badgesProvider);
  } catch (_) {}
}
