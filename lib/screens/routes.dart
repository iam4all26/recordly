import 'package:flutter/material.dart';
import 'catalog.dart';
import 'create_school_screen.dart';
import 'plans_screen.dart';
import 'academy_screen.dart';
import 'schemes_screen.dart';
import 'menu_screen.dart';
import 'gender_screen.dart';
import 'settings_screens.dart';
import 'ai_screen.dart';
import 'smtp_screen.dart';
import 'backups_screen.dart';
import 'migration_screen.dart';
import 'referrals_screen.dart';
import 'sms_store_screen.dart';
import 'sms_history_screen.dart';
import 'broadcast_screen.dart';
import 'app_versions_screen.dart';
import 'sms_gateway_screen.dart';
import 'trial_codes_screen.dart';
import 'widgets.dart';

/// The real screen for a catalog item, or a "Coming soon" page while it is not built yet.
Widget screenFor(SaItem it) {
  switch (it.title) {
    case 'Create School':
      return const CreateSchoolScreen();
    case 'Subscription Plans':
      return const PlansScreen();
    case 'Trial Codes':
      return const TrialCodesScreen();
    case 'SMS Reseller Store':
      return const SmsStoreScreen();
    case 'SMS History':
      return const SmsHistoryScreen();
    case 'Broadcast System':
      return const BroadcastScreen();
    case 'SMS Gateway':
      return const SmsGatewayScreen();
    case 'Recordly Academy':
      return const AcademyScreen();
    case 'Global Scheme Library':
      return const SchemesScreen();
    case 'Global Menu Editor':
      return const MenuEditorScreen();
    case 'Gender Dictionary':
      return const GenderScreen();
    case 'Global Settings':
      return const GlobalSettingsScreen();
    case 'AI Configuration':
      return const AiScreen();
    case 'SMTP Configuration':
      return const SmtpScreen();
    case 'System Backups':
      return const BackupsScreen();
    case 'SQL Migration':
      return const MigrationScreen();
    case 'App Versions':
      return const AppVersionsScreen();
    case 'Referral Management':
      return const ReferralsScreen();
    default:
      return ComingSoonScreen(title: it.title, subtitle: it.sub, icon: it.icon);
  }
}

/// Items that are already built (used to hide the "Soon" chip).
const Set<String> builtTitles = {'Create School', 'Subscription Plans', 'Trial Codes', 'SMS Reseller Store', 'SMS History', 'Broadcast System', 'SMS Gateway', 'Recordly Academy', 'Global Scheme Library', 'Global Menu Editor', 'Gender Dictionary', 'Global Settings', 'AI Configuration', 'SMTP Configuration', 'System Backups', 'SQL Migration', 'Referral Management', 'App Versions'};
