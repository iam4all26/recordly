import 'package:flutter/material.dart';
import 'widgets.dart';

/// Shared building blocks for the soft modern premium look (header, cards, pills, menus, sheets, dialogs).

/// Curved school-colour header with a back tile, title, optional subtitle and trailing widget.
class RkHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;
  const RkHeader(this.title, {super.key, this.subtitle = '', this.trailing});

  @override
  Widget build(BuildContext context) {
    return CurvedHeader(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
      curve: 24,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Material(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                if (subtitle.isNotEmpty)
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            if (trailing != null) trailing!,
          ]),
        ),
      ),
    );
  }
}

/// Rounded white card with a hairline border. Tappable when [onTap] is set; optional coloured left accent.
class RkCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  const RkCard({
    super.key,
    required this.child,
    this.onTap,
    this.accent,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget inner = Padding(padding: padding, child: child);
    if (accent != null) {
      inner = IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 5, color: accent),
          Expanded(child: Padding(padding: padding, child: child)),
        ]),
      );
    }
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Material(
          color: Colors.transparent,
          child: onTap == null ? inner : InkWell(onTap: onTap, child: inner),
        ),
      ),
    );
  }
}

/// Soft tinted icon tile.
class RkTile extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;
  const RkTile(this.icon, {super.key, this.color, this.size = 46});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(size * 0.3)),
      child: Icon(icon, color: c, size: size * 0.5),
    );
  }
}

/// Status pill.
class RkPill extends StatelessWidget {
  final String text;
  final Color color;
  const RkPill(this.text, this.color, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
      );
}

/// Small icon and text, for facts on a card ("12 students").
class RkFact extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;
  const RkFact(this.icon, this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: color ?? cs.primary),
      const SizedBox(width: 4),
      Flexible(
        child: Text(text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ),
    ]);
  }
}

/// Pill tabs: the selected one is filled with the school colour.
class RkPillTabs extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  const RkPillTabs({super.key, required this.labels, required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          GestureDetector(
            onTap: () => onChanged(i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: i == index ? cs.primary : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Text(labels[i],
                  style: TextStyle(fontWeight: FontWeight.w700, color: i == index ? cs.onPrimary : cs.onSurface)),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Info box (tinted, icon and one message).
class RkInfo extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color? color;
  const RkInfo(this.text, {super.key, this.icon = Icons.info_outline, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(icon, color: c, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: c, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

/// Centred empty state.
class RkEmpty extends StatelessWidget {
  final IconData icon;
  final String text;
  const RkEmpty(this.text, {super.key, this.icon = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(36),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        RkTile(icon, size: 56),
        const SizedBox(height: 14),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, height: 1.35)),
      ]),
    );
  }
}

/// Section title with the small accent bar.
class RkSection extends StatelessWidget {
  final String text;
  const RkSection(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Row(children: [
        Container(width: 5, height: 18, decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 8),
        Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

/// Menu row: icon and text, red when destructive.
PopupMenuItem<String> rkMenuItem(BuildContext context, String value, IconData icon, String text, {bool danger = false}) {
  final cs = Theme.of(context).colorScheme;
  return PopupMenuItem<String>(
    value: value,
    child: Row(children: [
      Icon(icon, size: 20, color: danger ? cs.error : cs.primary),
      const SizedBox(width: 12),
      Text(text, style: TextStyle(fontWeight: FontWeight.w600, color: danger ? cs.error : cs.onSurface)),
    ]),
  );
}

/// The 3-dot menu shape used everywhere.
ShapeBorder rkMenuShape() => RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));

/// Rounded confirmation dialog. Destructive confirmations use red.
Future<bool> rkConfirm(BuildContext context,
    {required String title, required String text, required String action, IconData icon = Icons.help_outline, bool danger = false}) async {
  final cs = Theme.of(context).colorScheme;
  final tone = danger ? cs.error : cs.primary;
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(icon, color: tone, size: 28),
          ),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(text, style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: danger ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError) : null,
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action),
              ),
            ),
          ]),
        ]),
      ),
    ),
  );
  return r == true;
}

/// Top of a form sheet: handle, close, icon tile, title and optional subtitle.
class RkSheetTop extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  const RkSheetTop(this.icon, this.title, {super.key, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Center(
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(color: cs.outlineVariant, borderRadius: BorderRadius.circular(4)),
        ),
      ),
      const SizedBox(height: 4),
      IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        alignment: Alignment.centerLeft,
        onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.close),
      ),
      const SizedBox(height: 4),
      Row(children: [
        RkTile(icon, size: 52),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            if (subtitle != null && subtitle!.isNotEmpty)
              Text(subtitle!, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ),
      ]),
      const SizedBox(height: 18),
    ]);
  }
}

/// Input decoration with a leading icon in the school colour.
InputDecoration rkDeco(BuildContext context, String label, IconData icon, {String? hint, String? helper}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helper,
    helperMaxLines: 2,
    prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.primary),
  );
}

/// Full-width button with an icon, label always on one line.
class RkButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  const RkButton(this.label, {super.key, required this.icon, required this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: busy ? null : onPressed,
      icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}
