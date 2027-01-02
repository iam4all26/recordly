import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';

/// Opens a linked school with a short animation: a card with the school's name fades in over the screen while the switch happens,
/// then the app shows the new school's home. Returns an error text (and leaves the current school as it was), or null when it worked.
Future<String?> switchSchoolAnimated(BuildContext context, WidgetRef ref, {required String code, required String name}) async {
  final nav = Navigator.of(context, rootNavigator: true);
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (c, _, __) => _SwitchCard(name: name),
    transitionBuilder: (c, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween<double>(begin: 0.92, end: 1).animate(curved), child: child),
      );
    },
  );
  String? err;
  try {
    // the card stays up for at least a moment so the change can be seen, even when the switch is quick
    await Future.wait<void>([
      ref.read(appProvider.notifier).switchToSchool(code),
      Future<void>.delayed(const Duration(milliseconds: 900)),
    ]);
  } on ApiException catch (e) {
    err = e.message;
  } catch (_) {
    err = 'Could not open that school. Check your connection and try again.';
  }
  if (err == null) {
    nav.popUntil((r) => r.isFirst); // closes the card and every page of the school we left
  } else {
    nav.pop(); // closes the card only
  }
  return err;
}

class _SwitchCard extends StatelessWidget {
  final String name;
  const _SwitchCard({required this.name});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: Center(
        child: Material(
          color: cs.surface,
          elevation: 8,
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 28, 32, 26),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: cs.primaryContainer,
                child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: cs.onPrimaryContainer)),
              ),
              const SizedBox(height: 16),
              Text('Opening', style: TextStyle(color: cs.onSurfaceVariant)),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 18),
              SizedBox(width: 160, child: ClipRRect(borderRadius: BorderRadius.circular(8), child: const LinearProgressIndicator(minHeight: 5))),
            ]),
          ),
        ),
      ),
    );
  }
}
