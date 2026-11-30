import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SchoolLogo extends StatelessWidget {
  final String? url;
  final double size;
  const SchoolLogo({super.key, this.url, this.size = 88});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: cs.primaryContainer,
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: Icon(Icons.school, size: size / 2, color: cs.onPrimaryContainer),
    );
    if (url == null || url!.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size / 4),
      child: CachedNetworkImage(
        imageUrl: url!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, __) => fallback,
        errorWidget: (_, __, ___) => fallback,
      ),
    );
  }
}

class ErrorBox extends StatelessWidget {
  final String message;
  const ErrorBox(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(message, style: TextStyle(color: cs.onErrorContainer)),
    );
  }
}

// ---------------------------------------------------------------------------
// Recordly design kit (used by the splash, welcome, sign-in and home screens)
// ---------------------------------------------------------------------------

/// Dark-to-bright brand gradient built from the current colour scheme.
LinearGradient brandGradient(ColorScheme cs) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color.lerp(cs.primary, Colors.black, 0.5)!, cs.primary],
    );

/// The Recordly mark: the app icon on a white rounded tile.
class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 88});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.26),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.18),
        child: Image.asset('assets/icon/app_icon.png', fit: BoxFit.contain),
      ),
    );
  }
}

/// A gradient panel with a curved bottom edge. Put your header content in [child].
class CurvedHeader extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double curve;
  const CurvedHeader({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(24, 24, 24, 48),
    this.curve = 34,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ClipPath(
        clipper: _CurveClipper(curve),
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(gradient: brandGradient(cs)),
          child: child,
        ),
      ),
    );
  }
}

class _CurveClipper extends CustomClipper<Path> {
  final double curve;
  const _CurveClipper(this.curve);

  @override
  Path getClip(Size size) {
    final p = Path()..lineTo(0, size.height - curve);
    p.quadraticBezierTo(size.width / 2, size.height + curve * 0.4, size.width, size.height - curve);
    p.lineTo(size.width, 0);
    p.close();
    return p;
  }

  @override
  bool shouldReclip(covariant _CurveClipper old) => old.curve != curve;
}

/// Soft accent colours for tiles, so the home screen is not one flat colour.
const List<Color> kAccents = [
  Color(0xFF2F6BFF), // blue
  Color(0xFF12A150), // green
  Color(0xFFF08A00), // orange
  Color(0xFF7A3FE0), // purple
  Color(0xFF0E9AA7), // teal
  Color(0xFFE0457B), // pink
];

Color accentAt(int i) => kAccents[i % kAccents.length];

/// A round-cornered icon with a tinted background.
class AccentIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const AccentIcon(this.icon, {super.key, required this.color, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, color: color, size: size * 0.52),
    );
  }
}

/// A number with a label, for the dashboard summary cards.
class StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            AccentIcon(icon, color: color, size: 42),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.labelMedium),
                  const SizedBox(height: 2),
                  Text(value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A bold heading for a block of the home screen.
class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
      child: Text(text,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w800)),
    );
  }
}

/// Round avatar: the person's photo, or their initials.
class PersonAvatar extends StatelessWidget {
  final String? photoUrl;
  final String name;
  final double radius;
  const PersonAvatar({super.key, this.photoUrl, required this.name, this.radius = 26});

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final has = photoUrl != null && photoUrl!.isNotEmpty;
    return CircleAvatar(
      radius: radius,
      backgroundColor: cs.primaryContainer,
      backgroundImage: has ? NetworkImage(photoUrl!) : null,
      child: has
          ? null
          : Text(_initials,
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: radius * 0.72,
                  color: cs.onPrimaryContainer)),
    );
  }
}
