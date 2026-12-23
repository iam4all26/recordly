import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';

/// The website's "Holiday Announcement!" popup (admin, bursar and teacher dashboards): shown once for each holiday date,
/// with icons floating up behind the card. It appears only while today is inside the current term.
class _Holiday {
  final String name;
  final DateTime date;
  final bool isToday;
  const _Holiday(this.name, this.date, this.isToday);
}

const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'
];
String _longDate(DateTime d) => '${_days[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}, ${d.year}';

Future<void> maybeShowHolidayCelebration(BuildContext context, WidgetRef ref) async {
  final list = <_Holiday>[];
  try {
    final d = await ref.read(appProvider.notifier).authed('GET', 'academics/holidays/week');
    for (final e in ((d is Map ? d['holidays'] : null) as List? ?? const [])) {
      if (e is! Map) continue;
      final dt = DateTime.tryParse('${e['date']}');
      if (dt == null) continue;
      list.add(_Holiday('${e['name']}', dt, e['is_today'] == true));
    }
  } catch (_) {
    return; // offline or not allowed: stay quiet
  }
  if (list.isEmpty) return;
  final first = list.first.date;
  final key = 'holiday_viewed_${first.year}-${first.month.toString().padLeft(2, '0')}-${first.day.toString().padLeft(2, '0')}';
  final prefs = ref.read(prefsProvider);
  if (prefs.getBool(key) == true) return;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    builder: (_) => _HolidayDialog(list),
  );
  await prefs.setBool(key, true); // like the website: remembered once it is closed
}

class _HolidayDialog extends StatefulWidget {
  final List<_Holiday> items;
  const _HolidayDialog(this.items);

  @override
  State<_HolidayDialog> createState() => _HolidayDialogState();
}

class _HolidayDialogState extends State<_HolidayDialog> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// One floating icon: rises from the bottom to the top of the card, growing in then shrinking and fading out
  /// (the website's pop-and-float keyframes).
  Widget _floater(double left, double delaySeconds, IconData icon, Color color, double w, double h) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final p = ((_c.value - delaySeconds / 4) % 1 + 1) % 1;
        final e = Curves.easeInOut.transform(p);
        final op = p < 0.5 ? p * 2 : (1 - p) * 2;
        final scale = p < 0.5 ? 0.5 + p : 1.0 - (p - 0.5) * 0.4;
        return Positioned(
          left: w * left,
          top: h * (0.92 - e * 0.85),
          child: Opacity(opacity: op.clamp(0.0, 1.0), child: Transform.scale(scale: scale, child: Icon(icon, size: 30, color: color))),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Material(
            color: cs.surface,
            child: Stack(children: [
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (_, box) => Stack(children: [
                    _floater(0.10, 0, Icons.celebration, const Color(0xFFF87171), box.maxWidth, box.maxHeight),
                    _floater(0.80, 1.1, Icons.auto_awesome, const Color(0xFFFACC15), box.maxWidth, box.maxHeight),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.event_available, size: 52, color: Color(0xFFEAB308)),
                  const SizedBox(height: 10),
                  Text('Holiday Announcement!', textAlign: TextAlign.center, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  for (final h in widget.items) ...[
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: h.isToday ? 'Today is ' : 'Upcoming: '),
                        TextSpan(text: h.name, style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
                        const TextSpan(text: '.'),
                      ]),
                      textAlign: TextAlign.center,
                      style: t.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                      child: Text(_longDate(h.date), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Great!')),
                  ),
                ]),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close, color: cs.onSurfaceVariant),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
