import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'school_settings_screens.dart';
import 'score_entry_settings_screen.dart';
import 'settings_general_screen.dart';
import 'settings_sessions_screen.dart';
import 'settings_structure_screen.dart';
import 'settings_sms_screen.dart';
import 'settings_calendar_screen.dart';
import 'settings_locations_screen.dart';
import 'settings_payments_screen.dart';
import 'settings_appearance_screen.dart';
import 'widgets.dart';

class _Item {
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? screen; // null = not built yet
  const _Item(this.title, this.subtitle, this.icon, [this.screen]);
}

/// Admin hub: every school setting opens from here. Items without a screen are shown as coming soon.
class SettingsHubScreen extends ConsumerWidget {
  const SettingsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final school = ref.watch(appProvider).school;
    final t = Theme.of(context).textTheme;
    final items = <_Item>[
      const _Item('General settings', 'School profile, logo, assessment, session, attendance, schedule',
          Icons.tune, GeneralSettingsScreen()),
      const _Item('SMS settings', 'Sender name, balance, test message', Icons.sms,
          SettingsSmsScreen()),
      const _Item('Attendance locations', 'Places where staff can sign in (multi-location)', Icons.pin_drop,
          SettingsLocationsScreen()),
      const _Item('Payments', 'Online payment methods and bank details', Icons.account_balance, SettingsPaymentsScreen()),
      const _Item('Score entry', 'Require subject assignment before entering scores', Icons.assignment_ind_outlined, ScoreEntrySettingsScreen()),
      const _Item('Email system', 'Check that school emails are being delivered', Icons.mail_outline, EmailSettingsScreen()),
      const _Item('Voice assistant', 'Spoken welcome briefing on the website', Icons.record_voice_over, VoiceSettingsScreen()),
      const _Item('Public website', 'Headings, about text, contacts and social links', Icons.public, PublicWebsiteScreen()),
      const _Item('Appearance', 'School colour', Icons.palette, SettingsAppearanceScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('School settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                SchoolLogo(url: school?.logoUrl, size: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(school?.name ?? 'School',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text('Only the school admin can change these settings.',
                        style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < items.length; i++)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                leading: AccentIcon(items[i].icon,
                    color: items[i].screen == null ? Colors.grey : accentAt(i)),
                title: Text(items[i].title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(items[i].screen == null ? 'Coming soon' : items[i].subtitle),
                trailing: items[i].screen == null ? null : const Icon(Icons.chevron_right),
                onTap: () {
                  final s = items[i].screen;
                  if (s == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${items[i].title} is coming soon.')));
                    return;
                  }
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => s));
                },
              ),
            ),
        ],
      ),
    );
  }
}
