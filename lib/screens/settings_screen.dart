import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final p = app.profile;
    final school = app.school;
    final ctrl = ref.read(appProvider.notifier);

    Future<void> run(Future<void> Function() action) async {
      Navigator.of(context).popUntil((r) => r.isFirst);
      await action();
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (p != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundImage: (p.photoUrl != null && p.photoUrl!.isNotEmpty)
                        ? NetworkImage(p.photoUrl!)
                        : null,
                    child: (p.photoUrl == null || p.photoUrl!.isEmpty)
                        ? const Icon(Icons.person)
                        : null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: Theme.of(context).textTheme.titleMedium),
                        Text(p.roleLabel),
                        if (p.regNumber != null && p.regNumber!.isNotEmpty) Text(p.regNumber!),
                        if (p.email != null && p.email!.isNotEmpty) Text(p.email!),
                        if (p.phone != null && p.phone!.isNotEmpty) Text(p.phone!),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 12),
          if (school != null)
            Card(
              child: ListTile(
                leading: SchoolLogo(url: school.logoUrl, size: 40),
                title: Text(school.name),
                subtitle: Text('School code: ${school.code}'),
              ),
            ),
          const SizedBox(height: 12),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.swap_horiz),
                title: const Text('Change school'),
                onTap: () async {
                  if (await _confirm(context, 'Change school?',
                      'You will be signed out and asked for a new school code.', 'Change')) {
                    if (context.mounted) await run(() => ctrl.changeSchool());
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Sign out'),
                onTap: () async {
                  if (await _confirm(context, 'Sign out?',
                      'You will need to sign in again on this phone.', 'Sign out')) {
                    if (context.mounted) await run(() => ctrl.logout());
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.devices),
                title: const Text('Sign out on all devices'),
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
      ),
    );
  }
}
