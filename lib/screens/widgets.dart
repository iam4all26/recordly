import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';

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
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.error.withValues(alpha: 0.25)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.error_outline, size: 20, color: cs.onErrorContainer),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: TextStyle(color: cs.onErrorContainer, fontWeight: FontWeight.w500))),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Recordly design kit (used by the splash, welcome, sign-in and home screens)
// ---------------------------------------------------------------------------

/// Dark-to-bright brand gradient built from the current colour scheme.
LinearGradient brandGradient(ColorScheme cs) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(cs.primary, Colors.black, 0.30)!,
        cs.primary,
        Color.lerp(cs.primary, Colors.white, 0.14)!,
      ],
      stops: const [0.0, 0.62, 1.0],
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
          decoration: BoxDecoration(gradient: brandGradient(cs)),
          // The circles are placed against the real edges of the header (the padding only moves the content),
          // so they come out of the screen edges instead of floating.
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned(right: -48, top: -56, child: _GlowCircle(190, Colors.white.withValues(alpha: 0.10))),
            Positioned(left: -64, bottom: -90, child: _GlowCircle(210, Colors.white.withValues(alpha: 0.07))),
            Positioned(right: 70, bottom: -26, child: _GlowCircle(70, Colors.white.withValues(alpha: 0.08))),
            Padding(padding: padding, child: child),
          ]),
        ),
      ),
    );
  }
}

class _GlowCircle extends StatelessWidget {
  final double size;
  final Color color;
  const _GlowCircle(this.size, this.color);

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle)));
}

/// Fades a block in while sliding it up a little. [index] staggers a list so items arrive one after another.
class FadeSlideIn extends StatelessWidget {
  final Widget child;
  final int index;
  const FadeSlideIn({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final ms = 320 + (index > 8 ? 8 : index) * 55;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      builder: (context, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: c),
      ),
      child: child,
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

/// A solid, glossy colour tile with a white icon: the look of the module lists and the home grid.
class ColorTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const ColorTile(this.icon, {super.key, required this.color, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.24)!, color, Color.lerp(color, Colors.black, 0.16)!],
          stops: const [0.0, 0.5, 1.0],
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.32), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.5),
    );
  }
}

/// The small rounded arrow at the end of a module row.
class ChevronPill extends StatelessWidget {
  const ChevronPill({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.primary;
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(11)),
      child: Icon(Icons.chevron_right, size: 20, color: c),
    );
  }
}

/// A round-cornered icon with a tinted background.
class AccentIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const AccentIcon(this.icon, {super.key, required this.color, this.size = 44});

  @override
  Widget build(BuildContext context) {
    // The tile colours used to be a fixed palette; they now follow the school's own colour.
    // Status colours (red for sign out and so on) are not in that palette and stay as given.
    final c = kAccents.contains(color) ? Theme.of(context).colorScheme.primary : color;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.withValues(alpha: 0.22), c.withValues(alpha: 0.08)],
        ),
        border: Border.all(color: c.withValues(alpha: 0.12)),
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Icon(icon, color: c, size: size * 0.52),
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
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            ColorTile(icon, color: color, size: 38),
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
/// One shared photo store for every list: pictures are kept on the phone (up to 5000, for 90 days), so a passport
/// that was opened once shows instantly next time, even offline.
final CacheManager recordlyPhotoCache = CacheManager(
  Config('recordly_photos', stalePeriod: const Duration(days: 90), maxNrOfCacheObjects: 5000),
);

/// Picture addresses of students and staff, by id, from GET /photos (kept on the phone like other lists).
class PhotoBook {
  final Map<int, String> students;
  final Map<int, String> staff;
  const PhotoBook(this.students, this.staff);
  static const empty = PhotoBook({}, {});
}

final photoBookProvider = FutureProvider<PhotoBook>((ref) async {
  // Starts again whenever a different person signs in.
  ref.watch(appProvider.select((s) => '${s.school?.code}-${s.profile?.raw['type']}-${s.profile?.raw['id']}'));
  if (ref.read(appProvider).profile == null) return PhotoBook.empty;
  try {
    final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).cachedGet('photos') as Map);
    Map<int, String> conv(dynamic m) {
      final out = <int, String>{};
      if (m is Map) {
        m.forEach((k, v) {
          final id = int.tryParse('$k');
          if (id != null && v != null && '$v'.isNotEmpty) out[id] = '$v';
        });
      }
      return out;
    }

    return PhotoBook(conv(d['students']), conv(d['staff']));
  } catch (_) {
    // Try again shortly (no connection yet, or the list was not ready).
    final t = Timer(const Duration(seconds: 30), ref.invalidateSelf);
    ref.onDispose(t.cancel);
    return PhotoBook.empty;
  }
});

/// Shows a picture full size on top of the screen. Pinch to zoom, tap anywhere or press Close to leave.
Future<void> showPhotoZoom(BuildContext context, String url, {String title = ''}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => Navigator.of(ctx).pop(),
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: CachedNetworkImage(
                  imageUrl: url,
                  cacheManager: recordlyPhotoCache,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => const CircularProgressIndicator(color: Colors.white),
                  errorWidget: (_, __, ___) => const Text('The picture could not be shown.', style: TextStyle(color: Colors.white)),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(children: [
                Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16))),
                IconButton(onPressed: () => Navigator.of(ctx).pop(), icon: const Icon(Icons.close, color: Colors.white), tooltip: 'Close'),
              ]),
            ),
          ),
        ),
      ]),
    ),
  );
}

/// A round picture of a person. Shows the passport when there is one, otherwise the initials.
/// Pass [studentId] or [staffId] and the picture is found automatically; pass [photoUrl] when the address is already known.
class PersonAvatar extends ConsumerWidget {
  final String? photoUrl;
  final String name;
  final double radius;
  final int? studentId;
  final int? staffId;
  /// When true (the default) and there is a picture, touching it opens the picture full size.
  final bool zoomable;
  const PersonAvatar({super.key, this.photoUrl, required this.name, this.radius = 26, this.studentId, this.staffId, this.zoomable = true});

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    var url = photoUrl;
    if ((url == null || url.isEmpty) && (studentId != null || staffId != null)) {
      final book = ref.watch(photoBookProvider).valueOrNull;
      if (book != null) url = studentId != null ? book.students[studentId] : book.staff[staffId];
    }
    final has = url != null && url.isNotEmpty;
    ImageProvider? img;
    if (has) {
      final px = (radius * 2 * MediaQuery.devicePixelRatioOf(context)).round();
      img = ResizeImage.resizeIfNeeded(px, null, CachedNetworkImageProvider(url, cacheManager: recordlyPhotoCache));
    }
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: cs.primaryContainer,
      // Initials stay underneath, so a missing or broken picture still shows the person's initials.
      foregroundImage: img,
      onForegroundImageError: has ? (_, __) {} : null,
      child: Text(_initials,
          style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: radius * 0.72,
              color: cs.onPrimaryContainer)),
    );
    if (!has || !zoomable) return avatar;
    return GestureDetector(onTap: () => showPhotoZoom(context, url!, title: name), child: avatar);
  }
}

// ---------------------------------------------------------------------------
// Modern selector: replaces the old dropdown menu everywhere.
// Looks like an input field; tapping opens a rounded bottom sheet with the
// choices, a tick on the current one, and a search box for long lists.
// Same parameters as DropdownButtonFormField, so screens only change the name.
// ---------------------------------------------------------------------------

/// Bottom sheet that always stays clear of the phone's navigation bar, so the last items can be reached and scrolled to.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
  Color? backgroundColor,
  ShapeBorder? shape,
  BoxConstraints? constraints,
  Clip? clipBehavior,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: backgroundColor,
    shape: shape,
    constraints: constraints,
    clipBehavior: clipBehavior,
    builder: (c) => SafeArea(top: false, child: builder(c)),
  );
}

class _Picked<T> {
  final T? value;
  const _Picked(this.value);
}

class PickField<T> extends StatelessWidget {
  final T? value;
  final InputDecoration decoration;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final VoidCallback? onClear; // when set and a value is chosen, an x button clears it (for optional fields)
  final bool isExpanded; // kept for easy switching from DropdownButtonFormField; the field is always full width

  const PickField({
    super.key,
    this.value,
    this.decoration = const InputDecoration(),
    required this.items,
    this.onChanged,
    this.onClear,
    this.isExpanded = true,
  });

  static String labelOf<T>(DropdownMenuItem<T> i) {
    final c = i.child;
    if (c is Text) return c.data ?? c.textSpan?.toPlainText() ?? '';
    return '';
  }

  Future<void> _open(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final picked = await showAppSheet<_Picked<T>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PickSheet<T>(
        title: decoration.labelText ?? 'Choose',
        items: items,
        value: value,
      ),
    );
    if (picked != null && onChanged != null) onChanged!(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = onChanged != null && items.isNotEmpty;
    final i = items.indexWhere((e) => e.value == value);
    final label = (decoration.labelText ?? decoration.hintText ?? 'Select').trim();
    final pre = decoration.prefixIcon;
    final icon = (pre is Icon && pre.icon != null) ? pre.icon! : guessPickIcon(label);
    final helper = decoration.helperText;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SelectorCard(
        label: label,
        icon: icon,
        text: i < 0 ? 'Select' : labelOf(items[i]),
        hasValue: i >= 0,
        enabled: enabled,
        onTap: () => _open(context),
        trailing: (onClear != null && i >= 0 && enabled)
            ? IconButton(
                tooltip: 'Clear',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close_rounded, size: 20, color: cs.onSurfaceVariant),
                onPressed: onClear,
              )
            : null,
      ),
      if (helper != null && helper.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
          child: Text(helper, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ),
    ]);
  }
}

/// Picks a sensible icon for a selector from its label, so every dropdown in the app gets the same icon tile.
IconData guessPickIcon(String label) {
  final l = label.toLowerCase().replaceAll('*', '').trim();
  bool has(List<String> k) => k.any(l.contains);
  if (has(['session', 'year'])) return Icons.calendar_month_outlined;
  if (has(['class', 'group'])) return Icons.groups_outlined;
  if (has(['term', 'period', 'month', 'week', 'semester', 'section', 'structure', 'level'])) return Icons.layers_outlined;
  if (has(['subject', 'course', 'lesson', 'topic'])) return Icons.menu_book_outlined;
  if (has(['student', 'pupil', 'child', 'parent'])) return Icons.person_outline;
  if (has(['staff', 'teacher', 'employee', 'user', 'done by', 'role'])) return Icons.badge_outlined;
  if (has(['gender', 'sex'])) return Icons.wc_outlined;
  if (has(['date', 'day', 'holiday'])) return Icons.event_outlined;
  if (has(['time'])) return Icons.schedule;
  if (has(['paid', 'payment', 'method', 'bank', 'fee', 'amount', 'salary'])) return Icons.payments_outlined;
  if (has(['location', 'address', 'mode'])) return Icons.location_on_outlined;
  if (has(['design', 'template', 'theme', 'colour', 'color'])) return Icons.palette_outlined;
  if (has(['status', 'show', 'filter', 'type', 'category', 'sort'])) return Icons.tune;
  return Icons.arrow_drop_down_circle_outlined;
}

/// The one look for every selector in the app: a gradient icon tile in the school colour, a small label over a bold value.
class SelectorCard extends StatelessWidget {
  final String label, text;
  final IconData icon;
  final bool hasValue, enabled;
  final VoidCallback? onTap;
  final Widget? trailing;
  const SelectorCard({
    super.key,
    required this.label,
    required this.icon,
    required this.text,
    this.hasValue = true,
    this.enabled = true,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final shown = label.replaceAll('*', '').trim();
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: enabled ? onTap : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 230;
              final valueStyle = t.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: wide ? 15.5 : 14.5,
                height: 1.25,
                color: hasValue ? cs.onSurface : cs.onSurfaceVariant,
              );
              final labelStyle = t.bodySmall?.copyWith(color: cs.onSurfaceVariant, fontSize: wide ? 12.5 : 12, fontWeight: FontWeight.w500, height: 1.2);
              final chevron = Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: cs.onSurfaceVariant);
              if (wide) {
                // Full-width card: tile on the left, label over value, value may use two lines.
                return Row(children: [
                  ColorTile(icon, color: cs.primary, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(shown, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle),
                      Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: valueStyle),
                    ]),
                  ),
                  if (trailing != null) trailing!,
                  chevron,
                ]);
              }
              // Half-width card: the tile and label share the top row so the value gets the whole card width.
              return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  ColorTile(icon, color: cs.primary, size: 30),
                  const SizedBox(width: 8),
                  Expanded(child: Text(shown, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle)),
                  if (trailing != null) trailing!,
                  chevron,
                ]),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: valueStyle),
                ),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

/// Compact selector card used on the redesigned screens (session / class / term pickers).
/// Shows a small label over the chosen value, so even narrow half-width cards stay readable.
/// Opens the same searchable picker sheet as [PickField].
class PickCard<T> extends StatelessWidget {
  final T? value;
  final String label;
  final IconData icon;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String hint;

  const PickCard({
    super.key,
    required this.label,
    required this.icon,
    required this.items,
    this.value,
    this.onChanged,
    this.hint = 'Select',
  });

  Future<void> _open(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final picked = await showAppSheet<_Picked<T>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PickSheet<T>(title: label.replaceAll('*', '').trim(), items: items, value: value),
    );
    if (picked != null && onChanged != null) onChanged!(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null && items.isNotEmpty;
    final i = items.indexWhere((e) => e.value == value);
    return SelectorCard(
      label: label,
      icon: icon,
      text: i < 0 ? hint : PickField.labelOf(items[i]),
      hasValue: i >= 0,
      enabled: enabled,
      onTap: () => _open(context),
    );
  }
}

class _PickSheet<T> extends StatefulWidget {
  final String title;
  final List<DropdownMenuItem<T>> items;
  final T? value;
  const _PickSheet({required this.title, required this.items, required this.value});

  @override
  State<_PickSheet<T>> createState() => _PickSheetState<T>();
}

class _PickSheetState<T> extends State<_PickSheet<T>> {
  String _q = '';
  final ScrollController _scroll = ScrollController();
  final GlobalKey _selKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // Bring the chosen item into view as soon as the list is on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _showSelected());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showSelected() {
    if (!mounted || !_scroll.hasClients) return;
    final ctx = _selKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, alignment: 0.35, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
      return;
    }
    // The row is not built yet (long list): jump near it, then settle on it.
    final idx = widget.items.indexWhere((e) => e.value == widget.value);
    if (idx < 0) return;
    final target = (idx * 62.0 - 120).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.jumpTo(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _selKey.currentContext;
      if (mounted && c != null) Scrollable.ensureVisible(c, alignment: 0.35);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final q = _q.toLowerCase();
    final shown = widget.items
        .where((e) => q.isEmpty || PickField.labelOf<T>(e).toLowerCase().contains(q))
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Text(widget.title, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            if (widget.items.length > 7)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v.trim()),
                  decoration: const InputDecoration(
                    hintText: 'Search',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
            Flexible(
              child: shown.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('Nothing matches.')),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      shrinkWrap: true,
                      physics: const AlwaysScrollableScrollPhysics(),
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final it = shown[i];
                        final sel = it.value == widget.value;
                        return Padding(
                          key: sel ? _selKey : null,
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: sel
                                ? cs.primaryContainer
                                : cs.surfaceContainerHighest.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => Navigator.of(context).pop(_Picked<T>(it.value)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                child: Row(children: [
                                  Expanded(
                                    child: Text(
                                      PickField.labelOf<T>(it),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                                        color: sel ? cs.onPrimaryContainer : cs.onSurface,
                                      ),
                                    ),
                                  ),
                                  if (sel) Icon(Icons.check_circle, color: cs.primary),
                                ]),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}


/// A soft tinted note with an info icon, used for hints under form fields.
class InfoChip extends StatelessWidget {
  final String text;
  const InfoChip(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(Icons.info_outline, size: 20, color: cs.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.3))),
      ]),
    );
  }
}

/// A line, a short label in the middle, a line.
class LabelDivider extends StatelessWidget {
  final String text;
  const LabelDivider(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(children: [
      Expanded(child: Divider(color: cs.outlineVariant)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ),
      Expanded(child: Divider(color: cs.outlineVariant)),
    ]);
  }
}

/// The white rounded panel that holds a form, with a soft school-coloured shadow.
class FormPanel extends StatelessWidget {
  final Widget child;
  const FormPanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: cs.primary.withValues(alpha: 0.10)),
        boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.14), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: child,
    );
  }
}

/// Label in the middle and a small round arrow at the end, for the main button of a form.
class ArrowLabel extends StatelessWidget {
  final String text;
  final IconData icon;
  const ArrowLabel(this.text, {super.key, this.icon = Icons.arrow_forward});

  @override
  Widget build(BuildContext context) {
    return Stack(alignment: Alignment.center, children: [
      Text(text),
      Align(
        alignment: Alignment.centerRight,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: Colors.white),
        ),
      ),
    ]);
  }
}


/// Lets people swipe left or right on the content to move to the next or previous tab,
/// for screens whose tabs are plain pills instead of a TabBarView.
class SwipeTabs extends StatelessWidget {
  final int index, count;
  final ValueChanged<int> onChanged;
  final Widget child;
  const SwipeTabs({super.key, required this.index, required this.count, required this.onChanged, required this.child});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -250 && index < count - 1) {
          onChanged(index + 1);
        } else if (v > 250 && index > 0) {
          onChanged(index - 1);
        }
      },
      child: child,
    );
  }
}

/// Session and Term pickers shared by the leave and loan lists. Changing the session asks the server for that session's terms
/// (term is passed as null so the server picks the first or current one).
class PeriodBar extends StatelessWidget {
  final List<Map<String, dynamic>> sessions;
  final List<Map<String, dynamic>> terms;
  final int? sessionId;
  final int? termId;
  final void Function(int? sessionId, int? termId) onChanged;

  const PeriodBar({
    super.key,
    required this.sessions,
    required this.terms,
    required this.sessionId,
    required this.termId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (sessions.isEmpty) return const SizedBox.shrink();
    return Row(children: [
      Expanded(
        child: PickCard<int?>(
          label: 'Session',
          icon: Icons.calendar_month_outlined,
          value: sessionId,
          items: [for (final s in sessions) DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
          onChanged: (v) {
            if (v == null || v == sessionId) return;
            onChanged(v, null);
          },
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: PickCard<int?>(
          label: 'Term',
          icon: Icons.layers_outlined,
          value: termId,
          items: [for (final t in terms) DropdownMenuItem<int?>(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
          onChanged: (v) {
            if (v == null || v == termId) return;
            onChanged(sessionId, v);
          },
        ),
      ),
    ]);
  }
}
