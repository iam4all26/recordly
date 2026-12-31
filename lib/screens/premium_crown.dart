import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'subscription_screen.dart';

/// Every feature that is not part of the Basic plan, with the plan that unlocks it (same rules as the server's plan gate and the website):
/// Standard = CBT, online results and AI tools; Premium = hostel, transport, library, store, security gate, transcripts, voice assistant.
/// Everyone sees the crown on these, whatever plan their school is on. A school on a lower plan is told what to upgrade to when it taps one.
const Map<String, String> featureTiers = {
  'CBT exams': 'Standard',
  'CBT schedule': 'Standard',
  'CBT activity': 'Standard',
  'CBT typed answers': 'Standard',
  'Question pictures': 'Standard',
  'Question bank': 'Standard',
  'Submit questions': 'Standard',
  'Review questions': 'Standard',
  'Review teachers questions': 'Standard',
  'AI exam generator': 'Standard',
  'Bank payments': 'Standard',
  'Result PIN fees': 'Standard',
  'Result PINs': 'Standard',
  'Hostel': 'Premium',
  'Transport': 'Premium',
  'Library': 'Premium',
  'Store': 'Premium',
  'Security gate': 'Premium',
  'Gate': 'Premium',
  'Gate scanner': 'Premium',
  'Transcripts': 'Premium',
  'Voice assistant': 'Premium',
};

/// Role names that only a Premium school can give (matches the server's role to feature map).
const Set<String> premiumRoles = {'store_keeper', 'librarian', 'driver', 'security', 'discipline_master', 'nurse'};

bool isPremiumTitle(String title) => featureTiers.containsKey(title.trim());

/// Does this plan include a feature of the given tier? Unknown or empty plans are never blocked here (the server decides).
bool planAllows(String plan, String tier) {
  final p = plan.toLowerCase();
  if (p == 'basic') return false;
  if (p == 'standard') return tier == 'Standard';
  return true;
}

/// Call before opening a feature page. Returns true when the school's plan includes it.
/// Otherwise it re-checks the plan with the server (in case the school just upgraded), and if the plan still falls short
/// it explains what is needed: the admin gets a button to the plans, everyone else is told to ask the administrator.
Future<bool> ensurePlan(BuildContext context, String title) async {
  final tier = featureTiers[title.trim()];
  if (tier == null) return true;
  final container = ProviderScope.containerOf(context);
  if (planAllows(container.read(appProvider).plan, tier)) return true;
  await container.read(appProvider.notifier).checkSubscription();
  final now = container.read(appProvider);
  if (planAllows(now.plan, tier)) return true;
  if (!context.mounted) return false;
  final admin = now.profile?.isAdmin ?? false;
  final have = now.plan.isEmpty ? 'current' : '${now.plan[0].toUpperCase()}${now.plan.substring(1)}';
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Center(child: PremiumCrown(size: 34)),
      title: Text('$title needs the $tier plan'),
      content: Text(admin
          ? 'Your school is on the $have plan. Upgrade to $tier or higher to use $title.'
          : 'Your school is on the $have plan. Please ask your school administrator to upgrade to $tier or higher.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(admin ? 'Not now' : 'OK')),
        if (admin) FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('View plans')),
      ],
    ),
  );
  if (go == true && context.mounted) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
  }
  return false;
}

/// A small gold crown drawn with code (Flutter has no crown icon built in).
class PremiumCrown extends StatelessWidget {
  final double size;
  const PremiumCrown({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Premium feature',
        child: SizedBox(width: size, height: size * 0.82, child: CustomPaint(size: Size(size, size * 0.82), painter: _CrownPainter())),
      );
}

class _CrownPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final body = Path()
      ..moveTo(0, h * 0.28)
      ..lineTo(w * 0.25, h * 0.58)
      ..lineTo(w * 0.5, 0)
      ..lineTo(w * 0.75, h * 0.58)
      ..lineTo(w, h * 0.28)
      ..lineTo(w * 0.9, h * 0.86)
      ..lineTo(w * 0.1, h * 0.86)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFD54F), Color(0xFFF59E0B)])
            .createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    canvas.drawPath(body, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.06
          ..color = const Color(0xFFB45309)
          ..strokeJoin = StrokeJoin.round);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.1, h * 0.9, w * 0.8, h * 0.1), Radius.circular(h * 0.05)),
      Paint()..color = const Color(0xFFB45309),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// A title followed by the crown when the feature is Premium.
class PremiumTitle extends StatelessWidget {
  final String title;
  final TextStyle? style;
  final int maxLines;
  const PremiumTitle(this.title, {super.key, this.style, this.maxLines = 2});

  @override
  Widget build(BuildContext context) {
    if (!isPremiumTitle(title)) return Text(title, style: style, maxLines: maxLines, overflow: TextOverflow.ellipsis);
    final size = (style?.fontSize ?? 14) + 2;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: Text(title, style: style, maxLines: maxLines, overflow: TextOverflow.ellipsis)),
      const SizedBox(width: 6),
      PremiumCrown(size: size),
    ]);
  }
}

/// Puts the crown on the top corner of a tile when the feature is Premium.
class PremiumCorner extends StatelessWidget {
  final String title;
  final Widget child;
  const PremiumCorner({super.key, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!isPremiumTitle(title)) return child;
    return Stack(clipBehavior: Clip.none, children: [
      child,
      const Positioned(top: 6, right: 8, child: PremiumCrown(size: 15)),
    ]);
  }
}
