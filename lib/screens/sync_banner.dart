import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/offline.dart';

/// Shown on the home screen when changes made without a connection are waiting, or could not be accepted.
class SyncBanner extends ConsumerWidget {
  const SyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncProvider);
    if (s.pending == 0 && s.failed.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(children: [
        if (s.pending > 0)
          Card(
            color: cs.secondaryContainer,
            child: ListTile(
              leading: Icon(Icons.cloud_upload, color: cs.onSecondaryContainer),
              title: Text('${s.pending} change${s.pending == 1 ? '' : 's'} waiting to upload',
                  style: TextStyle(color: cs.onSecondaryContainer)),
              subtitle: Text('Saved on this phone. They upload by themselves when you are online.',
                  style: TextStyle(color: cs.onSecondaryContainer)),
              trailing: s.syncing
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : TextButton(
                      onPressed: () => ref.read(syncProvider.notifier).flush(),
                      child: const Text('Upload now'),
                    ),
            ),
          ),
        for (var i = 0; i < s.failed.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Card(
              color: cs.errorContainer,
              child: ListTile(
                leading: Icon(Icons.error_outline, color: cs.onErrorContainer),
                title: Text('${s.failed[i]['label']} was not accepted',
                    style: TextStyle(color: cs.onErrorContainer)),
                subtitle: Text('${s.failed[i]['message']} Enter it again.',
                    style: TextStyle(color: cs.onErrorContainer)),
                trailing: TextButton(
                  onPressed: () => ref.read(syncProvider.notifier).dismissFailed(i),
                  child: const Text('Dismiss'),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
