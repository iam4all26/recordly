import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'school_switch_overlay.dart';

/// The other schools this admin has linked (empty when none, or when the list cannot be loaded).
final linkedSchoolsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code));
  final p = ref.read(appProvider).profile;
  if (p == null || p.type != 'staff' || !p.isAdmin) return const [];
  try {
    final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'schools/linked') as Map);
    return ((d['linked'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return const [];
  }
});

/// Lists the linked schools and switches to the one picked.
Future<void> showSwitchSchoolSheet(BuildContext context, WidgetRef ref, List<Map<String, dynamic>> linked) async {
  final pick = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Align(alignment: Alignment.centerLeft, child: Text('Switch school', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        ),
        for (final s in linked)
          ListTile(
            leading: CircleAvatar(child: Text('${s['name']}'.isEmpty ? '?' : '${s['name']}'[0].toUpperCase())),
            title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${s['code']}.recordly.ng'),
            onTap: () => Navigator.pop(c, s),
          ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (pick == null || !context.mounted) return;
  final err = await switchSchoolAnimated(context, ref, code: '${pick['code']}', name: '${pick['name']}');
  if (err != null && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(err)));
  }
}
