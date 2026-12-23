import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'holiday_celebration.dart';
import 'voice_briefing.dart';

/// Invisible widget on the home screen. The first time a staff member opens Home in an app session it shows what the
/// website shows after sign-in: the admin's voice briefing, then the holiday announcement (admin, bursar, teacher).
class HomeCelebrations extends ConsumerStatefulWidget {
  const HomeCelebrations({super.key});

  @override
  ConsumerState<HomeCelebrations> createState() => _HomeCelebrationsState();
}

class _HomeCelebrationsState extends ConsumerState<HomeCelebrations> {
  static final Set<String> _done = {}; // accounts already welcomed in this app session

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final p = ref.read(appProvider).profile;
    if (p == null || p.type != 'staff' || !mounted) return;
    if (!_done.add('${p.raw['id']}')) return;
    if (p.isAdmin) {
      try {
        final d = await fetchVoiceBriefing(ref);
        if (mounted && d['enabled'] == true) await showVoiceBriefing(context, d, autoIntro: true);
      } catch (_) {}
    }
    if (!mounted) return;
    if (p.roles.any(const {'admin', 'bursar', 'teacher'}.contains)) {
      await maybeShowHolidayCelebration(context, ref);
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
