import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';

/// Text for the home banner, or null when results are not locked (admin: whole school; teacher: own classes only).
final scoreLockBannerProvider = FutureProvider.autoDispose<String?>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  try {
    final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'scorelock/banner') as Map);
    return d['locked'] == true ? '${d['message']}' : null;
  } catch (_) {
    return null;
  }
});

/// Small notice on the home screen while results are locked.
class ScoreLockBanner extends ConsumerWidget {
  const ScoreLockBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = ref.watch(scoreLockBannerProvider).valueOrNull;
    if (text == null || text.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        color: cs.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.lock, size: 20, color: cs.onSecondaryContainer),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(color: cs.onSecondaryContainer, fontSize: 13.5, height: 1.3))),
          ]),
        ),
      ),
    );
  }
}

/// Shown the moment anyone touches a locked box or tries to save.
Future<void> showResultsLockedDialog(BuildContext context, [String? message]) {
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.lock, size: 32),
      title: const Text('Results are locked'),
      content: Text(
        (message == null || message.isEmpty) ? 'Scores are locked for this term. The administrator must unlock them before anything can be changed.' : message,
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
    ),
  );
}
