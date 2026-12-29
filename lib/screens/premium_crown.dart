import 'package:flutter/material.dart';

/// Features that need the school's Premium plan (same list as the website's Premium features and the server's plan rules:
/// hostel, transport, library, store (inventory), security gate, transcripts, voice assistant).
/// Everywhere one of these is listed in the app it carries the gold crown.
const Set<String> premiumTitles = {
  'Hostel',
  'Transport',
  'Library',
  'Store',
  'Security gate',
  'Gate',
  'Gate scanner',
  'Transcripts',
  'Voice assistant',
};

/// Role names that only a Premium school can give (matches the server's role to feature map).
const Set<String> premiumRoles = {'store_keeper', 'librarian', 'driver', 'security', 'discipline_master', 'nurse'};

bool isPremiumTitle(String title) => premiumTitles.contains(title.trim());

/// A small gold crown drawn with code (Flutter has no crown icon built in).
class PremiumCrown extends StatelessWidget {
  final double size;
  const PremiumCrown({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Premium feature',
        child: SizedBox(width: size, height: size * 0.82, child: CustomPaint(painter: _CrownPainter())),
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
