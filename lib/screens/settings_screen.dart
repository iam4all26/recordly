import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import '../core/theme_mode.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<bool> _confirm(BuildContext context, String title, String body, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return r == true;
  }

  Widget _info(BuildContext context, IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(children: [
        Icon(icon, size: 15, color: Theme.of(context).colorScheme.outline),
        const SizedBox(width: 6),
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final p = app.profile;
    final school = app.school;
    final ctrl = ref.read(appProvider.notifier);
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    Future<void> run(Future<void> Function() action) async {
      Navigator.of(context).popUntil((r) => r.isFirst);
      await action();
    }

    return Scaffold(
      body: Column(children: [
        RkHeader('Settings', subtitle: 'Your account and this phone', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.settings_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
        Expanded(child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (p != null)
            RkCard(
              margin: const EdgeInsets.only(bottom: 4),
              padding: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  PersonAvatar(photoUrl: p.photoUrl, name: p.name, radius: 34),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: cs.primaryContainer,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(p.roleLabel,
                              style: TextStyle(
                                  color: cs.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12)),
                        ),
                        const SizedBox(height: 6),
                        if (p.regNumber != null && p.regNumber!.isNotEmpty)
                          _info(context, Icons.badge_outlined, p.regNumber!),
                        if (p.email != null && p.email!.isNotEmpty)
                          _info(context, Icons.mail_outline, p.email!),
                        if (p.phone != null && p.phone!.isNotEmpty)
                          _info(context, Icons.phone_outlined, p.phone!),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          if (school != null) ...[
            const SectionTitle('School'),
            RkCard(
              margin: const EdgeInsets.only(bottom: 4),
              padding: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: SchoolLogo(url: school.logoUrl, size: 44),
                title: Text(school.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('School code: ${school.code}'),
              ),
            ),
          ],
          const SectionTitle('Display'),
          RkCard(
            margin: const EdgeInsets.only(bottom: 4),
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Theme', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Applies on this phone only.', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto), label: Text('System')),
                      ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode), label: Text('Light')),
                      ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode), label: Text('Dark')),
                    ],
                    selected: {ref.watch(themeModeProvider)},
                    onSelectionChanged: (v) => ref.read(themeModeProvider.notifier).set(v.first),
                  ),
                ),
              ]),
            ),
          ),
          const SectionTitle('Account'),
          RkCard(
            margin: const EdgeInsets.only(bottom: 4),
            padding: EdgeInsets.zero,
            child: Column(children: [
              ListTile(
                leading: AccentIcon(Icons.swap_horiz, color: accentAt(0), size: 38),
                title: const Text('Change school'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  if (await _confirm(context, 'Change school?',
                      'You will be signed out and asked for a new school code.', 'Change')) {
                    if (context.mounted) await run(() => ctrl.changeSchool());
                  }
                },
              ),
              const Divider(),
              ListTile(
                leading: AccentIcon(Icons.logout, color: accentAt(2), size: 38),
                title: const Text('Sign out'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  if (await _confirm(context, 'Sign out?',
                      'You will need to sign in again on this phone.', 'Sign out')) {
                    if (context.mounted) await run(() => ctrl.logout());
                  }
                },
              ),
              const Divider(),
              ListTile(
                leading: const AccentIcon(Icons.devices, color: Color(0xFFD64545), size: 38),
                title: const Text('Sign out on all devices'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  if (await _confirm(context, 'Sign out everywhere?',
                      'Every phone signed in to your account will be signed out.', 'Sign out all')) {
                    if (context.mounted) await run(() => ctrl.logout(all: true));
                  }
                },
              ),
            ]),
          ),
        ],
      )),
      ]),
    );
  }
}
