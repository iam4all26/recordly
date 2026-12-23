import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

/// Lists the school setup steps. Setting them up is done on the school website for now.
class SetupScreen extends ConsumerWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(setupStatusProvider);
    final school = ref.watch(appProvider).school;
    final host = school == null ? '' : '${school.code}.recordly.ng';
    return Scaffold(
      body: Column(children: [
        RkHeader('School setup', subtitle: 'Steps to get your school ready', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.checklist, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
        Expanded(child: status.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: ErrorBox(e.toString()),
        ),
        data: (s) {
          if (!s.available) {
            return const Center(child: Text('Setup information is not available.'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                s.complete
                    ? 'Everything is set up.'
                    : s.canFix
                        ? 'Finish these steps on the school website ($host). Open the link shown under each step in your phone browser.'
                        : 'Your school is not fully set up yet. Please ask your school administrator to finish the steps below.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              if (s.steps.isNotEmpty) ...[
                RkCard(
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${s.steps.where((e) => e.done).length} of ${s.steps.length} steps done',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          value: s.steps.where((e) => e.done).length / s.steps.length,
                        ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              for (final step in s.steps)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: RkCard(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: Icon(
                        step.done ? Icons.check_circle : Icons.radio_button_unchecked,
                        color: step.done
                            ? Colors.green
                            : Theme.of(context).colorScheme.outline,
                      ),
                      title: Text(step.label),
                      subtitle: Text(
                        step.done
                            ? 'Done'
                            : (s.canFix && step.webPath.isNotEmpty
                                ? '${step.hint}\n$host${step.webPath.startsWith('/') ? '' : '/'}${step.webPath}'
                                : step.hint),
                      ),
                      isThreeLine: !step.done && step.hint.isNotEmpty,
                    ),
                  ),
                ),
            ],
          );
        },
      )),
      ]),
    );
  }
}
