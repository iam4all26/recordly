import 'package:flutter/material.dart';

/// A titled white card that holds a group of settings rows or fields.
class SettingsGroup extends StatelessWidget {
  final String title;
  final String? hint;
  final List<Widget> children;
  const SettingsGroup({super.key, required this.title, this.hint, required this.children});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              if (hint != null) ...[
                const SizedBox(height: 2),
                Text(hint!, style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// A row with a title, a short explanation and a switch.
class SwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const SwitchRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(subtitle,
                style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
        Switch(value: value, onChanged: onChanged),
      ]),
    );
  }
}

/// A read-only looking field that opens the time picker. Value is "HH:MM".
class TimeField extends StatelessWidget {
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  const TimeField({super.key, required this.label, required this.value, required this.onChanged});

  TimeOfDay _parse() {
    final p = value.split(':');
    final h = int.tryParse(p.isNotEmpty ? p[0] : '') ?? 8;
    final m = int.tryParse(p.length > 1 ? p[1] : '') ?? 0;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        FocusScope.of(context).unfocus();
        final picked = await showTimePicker(context: context, initialTime: _parse());
        if (picked == null) return;
        final hh = picked.hour.toString().padLeft(2, '0');
        final mm = picked.minute.toString().padLeft(2, '0');
        onChanged('$hh:$mm');
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.schedule)),
        child: Text(value),
      ),
    );
  }
}

/// Seven day chips. [selected] holds lower-case names like "monday".
class DayChips extends StatelessWidget {
  final List<String> days;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  const DayChips({super.key, required this.days, required this.selected, required this.onChanged});

  String _label(String d) => d.isEmpty ? d : d[0].toUpperCase() + d.substring(1, 3);

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final d in days)
          FilterChip(
            label: Text(_label(d)),
            selected: selected.contains(d),
            onSelected: (on) {
              final next = {...selected};
              on ? next.add(d) : next.remove(d);
              onChanged(next);
            },
          ),
      ],
    );
  }
}
