import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'session.dart';

/// Platform overview. The number is how many months of growth to load (6 or 12).
final overviewProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, months) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'overview', query: {'months': months});
  return Map<String, dynamic>.from(d as Map);
});

/// Revenue summary and the first page of payments for a period: all, month, year, today.
final revenueProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, period) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'revenue', query: {'period': period, 'limit': 5});
  return Map<String, dynamic>.from(d as Map);
});

/// Waiting school signups and renewals.
final pendingProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'pending');
  return Map<String, dynamic>.from(d as Map);
});

/// One school: details, payment history and the plan list.
final schoolDetailProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, id) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'schools/detail', query: {'id': id});
  return Map<String, dynamic>.from(d as Map);
});

/// Bumped whenever a school changes, so the list reloads.
final schoolsVersionProvider = StateProvider<int>((ref) => 0);

/// Subscription plans with how many schools use each.
final plansProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final d = Map<String, dynamic>.from(await ref.read(sessionProvider.notifier).call('GET', 'plans') as Map);
  return (d['plans'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

/// Latest trial codes.
final trialCodesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final d = Map<String, dynamic>.from(await ref.read(sessionProvider.notifier).call('GET', 'trial_codes') as Map);
  return (d['codes'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

/// SMS Reseller Store: wallet, totals, pricing tiers, purchase queue and school balances.
final smsStoreProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'sms/store');
  return Map<String, dynamic>.from(d as Map);
});

/// Academy categories (with video counts) and the audience/plan choices.
final academyCategoriesProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'academy/categories');
  return Map<String, dynamic>.from(d as Map);
});

/// Videos of one Academy category.
final academyVideosProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, id) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'academy/videos', query: {'category_id': id});
  return Map<String, dynamic>.from(d as Map);
});

/// Global scheme packs.
final schemesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final d = Map<String, dynamic>.from(await ref.read(sessionProvider.notifier).call('GET', 'schemes') as Map);
  return (d['schemes'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

/// Topics of one scheme pack.
final schemeItemsProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, id) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'schemes/items', query: {'scheme_id': id});
  return Map<String, dynamic>.from(d as Map);
});

/// Global menu for one role.
final menuProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, role) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'menu', query: {'role': role});
  return Map<String, dynamic>.from(d as Map);
});

/// Global settings (platform name, registration, support contacts, Paystack public key).
final settingsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = Map<String, dynamic>.from(await ref.read(sessionProvider.notifier).call('GET', 'settings') as Map);
  return Map<String, dynamic>.from(d['settings'] as Map);
});

/// AI providers: presets, what is saved (keys are never sent) and which one is active.
final aiProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'ai');
  return Map<String, dynamic>.from(d as Map);
});

/// SMTP email settings (the password is never sent).
final smtpProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = Map<String, dynamic>.from(await ref.read(sessionProvider.notifier).call('GET', 'smtp') as Map);
  return Map<String, dynamic>.from(d['settings'] as Map);
});

/// Backup files and the databases that can be backed up.
final backupsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'backups');
  return Map<String, dynamic>.from(d as Map);
});

/// Last SQL migration run (or null).
final migrationLogProvider = FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  final d = Map<String, dynamic>.from(await ref.read(sessionProvider.notifier).call('GET', 'migration/log') as Map);
  return d['log'] == null ? null : Map<String, dynamic>.from(d['log'] as Map);
});

/// Referral programme: settings, recent referrals and coupons, and the school list.
final referralsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'referrals');
  return Map<String, dynamic>.from(d as Map);
});

/// App version control: releases, the current rule per app + platform, and the choices for the form.
final releasesProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = await ref.read(sessionProvider.notifier).call('GET', 'releases');
  return Map<String, dynamic>.from(d as Map);
});
