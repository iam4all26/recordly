import 'package:flutter/material.dart';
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
import 'hubs.dart';
import 'subscription_screen.dart';
import 'parent_results_settings_screen.dart';
import 'referral_screen.dart';
import 'microsite_screens.dart';
import 'switch_school_screen.dart';

/// Admin hub: every school setting opens from here, in the same layout as the other hubs.
class SettingsHubScreen extends StatelessWidget {
  const SettingsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final hub = Hub('School settings', 'Profile, SMS, payments, scores, website and appearance', Icons.settings_applications, [
      HubCard('General settings', 'School profile, logo, assessment, session, attendance, schedule', Icons.tune, () => const GeneralSettingsScreen()),
      HubCard('SMS settings', 'Sender name, balance, test message', Icons.sms, () => const SettingsSmsScreen()),
      HubCard('Attendance locations', 'Places where staff can sign in (multi-location)', Icons.pin_drop, () => const SettingsLocationsScreen()),
      HubCard('Payments', 'Online payment methods and bank details', Icons.account_balance, () => const SettingsPaymentsScreen()),
      HubCard('Score entry', 'Require subject assignment before entering scores', Icons.assignment_ind_outlined, () => const ScoreEntrySettingsScreen()),
      HubCard('Email system', 'Check that school emails are being delivered', Icons.mail_outline, () => const EmailSettingsScreen()),
      HubCard('Voice assistant', 'Spoken welcome briefing on the website', Icons.record_voice_over, () => const VoiceSettingsScreen()),
      HubCard('Public website', 'Headings, about text, contacts and social links', Icons.public, () => const PublicWebsiteScreen()),
      HubCard('Website builder', 'Pictures, stages, campus life, milestones and testimonials', Icons.web, () => const MicrositeBuilderScreen()),
      HubCard('Website pages', 'About Us, admissions policy and other pages', Icons.article, () => const MicrositePagesScreen()),
      HubCard('Website gallery', 'Photos shown on the public website', Icons.photo_library, () => const MicrositeGalleryScreen()),
      HubCard('App install (PWA)', 'Install-as-app name, icon and popup', Icons.phone_android, () => const PwaSettingsScreen()),
      HubCard('Parent portal', 'Result access (free or PIN) and timetable for parents', Icons.family_restroom, () => const ParentResultsSettingsScreen()),
      HubCard('Appearance', 'School colour', Icons.palette, () => const SettingsAppearanceScreen()),
      HubCard('Subscription', 'Renew or upgrade your school plan and pay in the app', Icons.workspace_premium, () => const SubscriptionScreen()),
      HubCard('Referral and rewards', 'Wallet, coupons and referrals', Icons.card_giftcard, () => const ReferralScreen()),
      HubCard('Switch school', 'Run more than one school? Link them and move between them', Icons.swap_horiz, () => const SwitchSchoolScreen()),
    ]);
    return HubScreen(hub: hub, color: Theme.of(context).colorScheme.primary);
  }
}
