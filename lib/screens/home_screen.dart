import 'premium_crown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models.dart';
import '../core/state.dart';
import 'attendance_screen.dart';
import 'attendance_tools_screens.dart';
import 'store_ledger_screens.dart';
import 'change_password_screen.dart';
import 'leave_screen.dart';
import 'my_duties_screen.dart';
import 'expenses_screen.dart';
import 'fee_report_screen.dart';
import 'fees_screen.dart';
import 'ai_exam_screen.dart';
import 'cbt_teacher_answers_screen.dart';
import 'cbt_teacher_results_screen.dart';
import 'lessons_screen.dart';
import 'library_screens.dart';
import 'badges.dart';
import 'qbank_screens.dart';
import 'question_bank_screen.dart';
import 'my_loans_screen.dart';
import 'scheme_screens.dart';
import 'payslips_screen.dart';
import 'scores_screen.dart';
import 'notifications_screen.dart';
import '../core/theme_mode.dart';
import 'settings_hub_screen.dart';
import 'staff_rules_screen.dart';
import 'platform_message.dart';
import 'sync_banner.dart';
import 'setup_screen.dart';
import 'staff_attendance_screen.dart';
import 'admin_overview_screen.dart';
import 'admin_leaves_screen.dart';
import 'admit_student_screen.dart';
import 'downloads_screen.dart';
import 'hubs.dart';
import 'parent_home.dart';
import 'student_home.dart';
import 'home_celebrations.dart';
import 'voice_briefing.dart';
import 'manage_staff_screen.dart';
import 'manage_students_screen.dart';
import 'promote_students_screen.dart';
import 'settings_calendar_screen.dart';
import 'linked_schools.dart';
import 'score_lock_banner.dart';
import 'term_reminder.dart';
import 'widgets.dart';

Future<bool> _confirmDialog(BuildContext context, String title, String body, String action) async {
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

class _Tile {
  final String cap;
  final String label;
  final IconData icon;
  const _Tile(this.cap, this.label, this.icon);
}

/// The home menu is built from the capabilities the server returns.
/// Labels differ a little by account type; the order here is the order shown.
List<_Tile> _tilesFor(Profile p, {bool aiOff = false}) {
  final all = <_Tile>[
    _Tile('admin.overview', 'School overview', Icons.dashboard),
    _Tile('settings.manage', 'School settings', Icons.settings_applications),
    _Tile('students.manage', 'Students', Icons.groups),
    _Tile('staff.manage', 'Staff', Icons.badge),
    _Tile('staff_attendance.mark', 'Staff sign in', Icons.location_on),
    _Tile('attendance.mark', 'Take attendance', Icons.fact_check),
    _Tile('attendance.view', 'Attendance', Icons.event_available),
    _Tile('scores.enter', 'Enter scores', Icons.edit_note),
    _Tile('scores.view', 'Results', Icons.assessment),
    _Tile('broadsheet.view', 'Broadsheet', Icons.table_chart),
    _Tile('timetable.view', 'Timetable', Icons.calendar_month),
    _Tile('lessons.view', 'Lessons', Icons.menu_book),
    _Tile('lessons.view', 'AI exam generator', Icons.auto_awesome),
    _Tile('lessons.view', 'Question bank', Icons.history),
    _Tile('lessons.view', 'Submit questions', Icons.edit_note),
    _Tile('exams.take', 'Exams', Icons.quiz),
    _Tile('exams.manage', 'Manage exams', Icons.rule),
    _Tile('fees.collect', 'Collect fees', Icons.payments),
    _Tile('fees.view', 'Fees', Icons.receipt_long),
    _Tile('fees.reports', 'Fee reports', Icons.bar_chart),
    _Tile('expenses.manage', 'Expenses', Icons.account_balance_wallet),
    _Tile('payroll.manage', 'Payroll', Icons.request_quote),
    _Tile('me.payroll', 'My payslips', Icons.paid),
    _Tile('me.payroll', 'My loans', Icons.account_balance_wallet_outlined),
    _Tile('leave.request', 'My leave', Icons.event_busy),
    _Tile('leave.approve', 'Leave requests', Icons.beach_access),
    _Tile('students.admit', 'Admit student', Icons.person_add),
    _Tile('students.promote', 'Promote students', Icons.trending_up),
    _Tile('announcements.view', 'Announcements', Icons.campaign),
    _Tile('', 'Scheme of work', Icons.checklist),
    _Tile('', 'CBT exams', Icons.computer),
    _Tile('', 'CBT typed answers', Icons.fact_check_outlined),
    _Tile('', 'Review teachers questions', Icons.rule),
    _Tile('', 'Rules and regulations', Icons.gavel),
    _Tile('', 'School calendar', Icons.event),
    _Tile('', 'Notifications', Icons.notifications),
    _Tile('messages.use', 'Messages', Icons.chat),
    _Tile('facility.library', 'Library', Icons.local_library),
    _Tile('facility.store', 'Store', Icons.inventory_2),
    _Tile('facility.transport', 'Transport', Icons.directions_bus),
    _Tile('facility.hostel', 'Hostel', Icons.hotel),
    _Tile('facility.gate', 'Gate', Icons.security),
    _Tile('facility.view', 'School facilities', Icons.domain),
  ];
  final seen = <String>{};
  final staffAcct = p.type == 'staff';
  // admins review leave on the website, so they do not get the request tile
  return all
      .where((t) => (t.cap.isEmpty ? (p.type == 'staff' || t.label == 'School calendar') : p.can(t.cap)) && !(t.label == 'School calendar' && p.isAdmin) && !(t.cap == 'leave.request' && p.isAdmin) && !(t.label == 'My loans' && p.isAdmin) && !(aiOff && !p.isAdmin && t.label == 'AI exam generator') && !((t.label == 'AI exam generator' || t.label == 'Question bank' || t.label == 'Submit questions') && !p.roles.any(const {'head_teacher', 'teacher'}.contains)) && !(t.label == 'CBT exams' && !p.roles.contains('ict_officer')) && !(t.label == 'Review teachers questions' && !p.roles.contains('head_teacher')) && !(t.label == 'CBT typed answers' && !p.roles.any(const {'head_teacher', 'teacher'}.contains)) && !(t.label == 'Scheme of work' && !p.roles.any(const {'admin', 'head_teacher', 'teacher', 'ict_officer'}.contains)) && _screenFor(t, staffAcct) != null && seen.add(t.label))
      .toList();
}

/// The screen a tile opens, or null when that feature is not in the app yet.
Widget? _screenFor(_Tile tile, bool isStaff) {
  if (tile.cap == 'attendance.mark') return const AttendanceScreen();
  if (tile.cap == 'scores.enter') return const ScoresScreen();
  if (tile.cap.isEmpty && tile.label == 'Notifications') return const NotificationsScreen();
  if (tile.label == 'School calendar') return const SettingsCalendarScreen(readOnly: true);
  if (!isStaff) return null;
  if (tile.label == 'Rules and regulations') return const StaffRulesScreen();
  if (tile.label == 'My loans') return const MyLoansScreen();
  if (tile.label == 'Scheme of work') return const SchemeScreen();
  if (tile.label == 'CBT exams') return const CbtHubEntry();
  if (tile.label == 'CBT typed answers') return const CbtTeacherAnswersScreen();
  if (tile.label == 'CBT results') return const CbtTeacherResultsScreen();
  if (tile.label == 'Review teachers questions') return const ReviewQuestionsScreen();
  if (tile.label == 'AI exam generator') return const AiExamScreen();
  if (tile.label == 'Question bank') return const QuestionBankScreen();
  if (tile.label == 'Submit questions') return const SubmitQuestionsScreen();
  switch (tile.cap) {
    case 'lessons.view':
      return const LessonsScreen();
    case 'me.payroll':
      return const PayslipsScreen();
    case 'staff_attendance.mark':
      return const StaffAttendanceScreen();
    case 'leave.request':
      return const LeaveScreen();
    case 'admin.overview':
      return const AdminOverviewScreen();
    case 'settings.manage':
      return const SettingsHubScreen();
    case 'leave.approve':
      return const AdminLeavesScreen();
    case 'students.manage':
      return const ManageStudentsScreen();
    case 'staff.manage':
      return const ManageStaffScreen();
    case 'students.promote':
      return const PromoteStudentsScreen();
    case 'students.admit':
      return const AdmitStudentScreen();
    case 'fees.collect':
      return const FeesScreen();
    case 'fees.reports':
      return const ReportsEntryScreen();
    case 'expenses.manage':
      return const ExpensesScreen();
    case 'facility.library':
      return const LibraryScreen();
    case 'facility.store':
      return const StoreScreen();
    case 'facility.gate':
      return const GateScannerScreen();
  }
  return null;
}

Future<void> _openTile(BuildContext context, _Tile tile, bool isStaff) async {
  final screen = _screenFor(tile, isStaff);
  if (screen != null) {
    if (!await ensurePlan(context, tile.label)) return;
    if (!context.mounted) return;
    markBadgeSeen(context, tile.label);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)).then((_) => refreshBadges(context));
    return;
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('${tile.label} is coming soon.')));
}

const _shortLabels = {
  'attendance.mark': 'Attendance',
  'leave.approve': 'Leave',
  'scores.enter': 'Scores',
  'lessons.view': 'Lessons',
  'facility.library': 'Library',
  'fees.collect': 'Fees',
  'fees.reports': 'Reports',
  'expenses.manage': 'Expenses',
};

/// Up to three feature shortcuts for the bottom bar, chosen by role from features that already exist in the app.
List<_Tile> _shortcutsFor(Profile p, List<_Tile> tiles, bool isStaff) {
  final order = p.isAdmin
      ? ['fees.collect', 'fees.reports', 'leave.approve', 'expenses.manage']
      : p.roles.contains('librarian')
          ? ['facility.library', 'attendance.mark', 'scores.enter']
          : p.roles.contains('bursar')
          ? ['fees.collect', 'fees.reports', 'expenses.manage', 'attendance.mark']
          : ['attendance.mark', 'scores.enter', 'lessons.view', 'fees.collect', 'fees.reports', 'expenses.manage'];
  final out = <_Tile>[];
  for (final cap in order) {
    for (final t in tiles) {
      if (t.cap == cap && _screenFor(t, isStaff) != null) {
        out.add(t);
        break;
      }
    }
    if (out.length == (p.isAdmin ? 2 : 3)) break;
  }
  return out;
}

num _num(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

final _adminSummaryProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  final d = await ref.read(appProvider.notifier).cachedGet('admin/summary');
  return Map<String, dynamic>.from(d as Map);
});

final _myClassesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  final d = await ref
      .read(appProvider.notifier)
      .cachedGet('staff/classes', query: {'feature': 'attendance'});
  final list = (d is Map ? d['classes'] : null) as List? ?? const [];
  return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
});

final _myDutyProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  try {
    final d = await ref.read(appProvider.notifier).cachedGet('me/duty');
    return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  } catch (_) {
    return <String, dynamic>{};
  }
});

// ---------------------------------------------------------------------------

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _tab = 0; // 0 = Home, 1 = More
  static String? _passwordCheckedFor; // the account already checked in this app session

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkDefaultPassword());
  }

  /// A staff member who still has the factory password 123456 is asked to change it.
  Future<void> _checkDefaultPassword() async {
    final p = ref.read(appProvider).profile;
    if (p == null || p.type != 'staff') return;
    final key = '${p.raw['id']}';
    if (_passwordCheckedFor == key) return;
    _passwordCheckedFor = key;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'account/password-status') as Map);
      if (d['default_password'] == true && mounted) await showDefaultPasswordPrompt(context);
    } catch (_) {
      _passwordCheckedFor = null; // try again next time (for example when offline now)
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final profile = app.profile;
    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final isStaff = profile.type == 'staff';
    final aiOff = ((ref.watch(badgesProvider).valueOrNull?['flags']) is Map) && (ref.watch(badgesProvider).valueOrNull!['flags'] as Map)['ai_allowed'] == false;
    final tiles = _tilesFor(profile, aiOff: aiOff);
    final shortcuts = _shortcutsFor(profile, tiles, isStaff);

    // Bar: Home, then feature shortcuts (they open the screen), then More.
    final destinations = <NavigationDestination>[
      const NavigationDestination(
          icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
      for (final s in shortcuts)
        NavigationDestination(
            icon: Icon(s.icon), label: _shortLabels[s.cap] ?? s.label),
    ];
    // The round button sits in the middle, so the bar needs an even number of items.
    // More is reached from the profile picture; it only joins the bar when it is needed to balance it.
    // Admin always gets More (it takes the slot Leave had); other roles keep the old rule.
    if (profile.isAdmin || destinations.length.isOdd) {
      destinations.add(const NavigationDestination(
          icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view), label: 'More'));
    }
    final hasMore = destinations.length > 1 + shortcuts.length;
    final moreIndex = hasMore ? destinations.length - 1 : -1;

    // Back from the More screen returns to Home; only Home itself lets the app close.
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          _HomeTab(tiles: tiles, shortcuts: shortcuts, onOpenMore: () => setState(() => _tab = 1)),
          _MoreTab(tiles: tiles),
        ],
      ),
      bottomNavigationBar: _FloatingNav(
        destinations: destinations,
        selectedIndex: _tab == 0 ? 0 : moreIndex,
        onQuick: tiles.any((x) => _screenFor(x, isStaff) != null) ? () => _showQuickSheet(context, tiles, isStaff) : null,
        onSelected: (i) {
          if (i == 0) {
            setState(() => _tab = 0);
          } else if (hasMore && i == moreIndex) {
            setState(() => _tab = 1);
          } else {
            _openTile(context, shortcuts[i - 1], isStaff);
          }
        },
      ),
    ));
  }
}

// ---------------------------------------------------------------------------
// Floating navigation bar
// ---------------------------------------------------------------------------

/// Rounded bar that floats above the page: the active item is a filled pill in the school's colour
/// and the round button in the middle opens every page that already works.
class _FloatingNav extends StatelessWidget {
  final List<NavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback? onQuick;
  const _FloatingNav({required this.destinations, required this.selectedIndex, required this.onSelected, this.onQuick});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final card = Theme.of(context).cardTheme.color ?? cs.surface;
    final split = destinations.length ~/ 2; // the round button goes in the middle
    Widget item(int i) {
      final d = destinations[i];
      final on = i == selectedIndex;
      final fg = on ? cs.onPrimary : cs.onSurfaceVariant;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelected(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              gradient: on ? brandGradient(cs) : null,
              borderRadius: BorderRadius.circular(22),
              boxShadow: on ? [BoxShadow(color: cs.primary.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 5))] : null,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              IconTheme(
                data: IconThemeData(color: fg, size: 23),
                child: (on && d.selectedIcon != null) ? d.selectedIcon! : d.icon,
              ),
              const SizedBox(height: 3),
              Text(d.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: 10.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600)),
            ]),
          ),
        ),
      );
    }

    final kids = <Widget>[];
    for (var i = 0; i < destinations.length; i++) {
      if (i == split && onQuick != null) {
        kids.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: GestureDetector(
            onTap: onQuick,
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                gradient: brandGradient(cs),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFFC83D), width: 2.5),
                boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.45), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: Icon(Icons.add, color: cs.onPrimary, size: 30),
            ),
          ),
        ));
      }
      kids.add(item(i));
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: cs.primary.withValues(alpha: 0.14)),
            boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.22), blurRadius: 26, offset: const Offset(0, 10))],
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: kids),
        ),
      ),
    );
  }
}

/// Everything that already works, as big colour tiles, opened from the round button in the bar.
void _showQuickSheet(BuildContext context, List<_Tile> tiles, bool isStaff) {
  final ready = tiles.where((x) => _screenFor(x, isStaff) != null).toList();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Quick actions', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 8,
              childAspectRatio: 0.82,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < ready.length; i++)
                  InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _openTile(context, ready[i], isStaff);
                    },
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      ColorTile(ready[i].icon, color: accentAt(i), size: 48),
                      const SizedBox(height: 6),
                      _FixedLabel(
                        _shortLabels[ready[i].cap] ?? ready[i].label,
                        style: Theme.of(ctx).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600, height: 1.15),
                      ),
                    ]),
                  ),
              ],
            ),
          ]),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Home tab
// ---------------------------------------------------------------------------

class _HomeTab extends ConsumerWidget {
  final List<_Tile> tiles;
  final List<_Tile> shortcuts;
  final VoidCallback onOpenMore;
  const _HomeTab({required this.tiles, required this.shortcuts, required this.onOpenMore});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final profile = app.profile!;
    final school = app.school;
    final isStaff = profile.type == 'staff';
    final t = Theme.of(context).textTheme;
    final period = [
      if (profile.session != null) profile.session!,
      if (profile.term != null) profile.term!,
    ].join('  |  ');

    // Quick actions: the role's shortcuts first, then any other feature that already works.
    final working = tiles.where((x) => _screenFor(x, isStaff) != null).toList();
    final quick = <_Tile>[
      ...shortcuts,
      ...working.where((x) => !shortcuts.contains(x)),
    ].take(4).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(appProvider.notifier).refreshProfile();
        ref.invalidate(setupStatusProvider);
        ref.invalidate(_adminSummaryProvider);
        ref.invalidate(_myClassesProvider);
        ref.invalidate(_myDutyProvider);
        ref.invalidate(parentChildrenProvider);
        ref.invalidate(linkedSchoolsProvider);
        ref.invalidate(scoreLockBannerProvider);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          CurvedHeader(
            padding: EdgeInsets.fromLTRB(16, 0, 8, (isStaff && profile.can('admin.overview')) ? 58 : 30),
            curve: 26,
            child: Stack(children: [
              Positioned(
                right: 14,
                top: 92,
                child: IgnorePointer(child: Icon(Icons.school, size: 84, color: Colors.white.withValues(alpha: 0.30))),
              ),
              SafeArea(
                bottom: false,
                child: Column(children: [
                  const SizedBox(height: 8),
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: SchoolLogo(url: school?.logoUrl, size: 44),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text((school?.name ?? 'Recordly').toUpperCase(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.1)),
                        if ((school?.motto ?? '').trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(school!.motto!.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                        ],
                      ]),
                    ),
                    if (isStaff)
                      IconButton(
                        tooltip: 'Notifications',
                        visualDensity: VisualDensity.compact,
                        color: Colors.white,
                        icon: const Icon(Icons.notifications_none, size: 26),
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const NotificationsScreen())),
                      ),
                    if (isStaff && profile.isAdmin && (ref.watch(linkedSchoolsProvider).valueOrNull ?? const []).isNotEmpty)
                      IconButton(
                        tooltip: 'Switch school',
                        visualDensity: VisualDensity.compact,
                        color: Colors.white,
                        icon: const Icon(Icons.swap_horiz, size: 26),
                        onPressed: () => showSwitchSchoolSheet(context, ref, ref.read(linkedSchoolsProvider).valueOrNull ?? const []),
                      ),
                    if (isStaff && profile.isAdmin)
                      IconButton(
                        tooltip: 'Voice briefing',
                        visualDensity: VisualDensity.compact,
                        color: Colors.white,
                        icon: const Icon(Icons.mic_none, size: 26),
                        onPressed: () => openVoiceBriefing(context, ref),
                      ),
                    IconButton(
                      tooltip: 'Sign out',
                      visualDensity: VisualDensity.compact,
                      color: Colors.white,
                      icon: const Icon(Icons.logout, size: 24),
                      onPressed: () async {
                        if (await _confirmDialog(context, 'Sign out?', 'You will need to sign in again on this phone.', 'Sign out')) {
                          await ref.read(appProvider.notifier).logout();
                        }
                      },
                    ),
                  ]),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(children: [
                      // Touching the picture opens the More screen.
                      GestureDetector(
                        onTap: onOpenMore,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: PersonAvatar(photoUrl: profile.photoUrl, name: profile.name, radius: 30),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(
                            DateTime.now().hour < 12 ? 'Good morning,' : (DateTime.now().hour < 17 ? 'Good afternoon,' : 'Good evening,'),
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          Row(children: [
                            Flexible(
                              child: Text(profile.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(color: const Color(0xFFFFC83D), borderRadius: BorderRadius.circular(20)),
                              child: Text(profile.roleLabel, style: const TextStyle(color: Color(0xFF2B2100), fontSize: 11.5, fontWeight: FontWeight.w800)),
                            ),
                          ]),
                          if (period.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(children: [
                              const Icon(Icons.calendar_month, size: 14, color: Colors.white70),
                              const SizedBox(width: 5),
                              Flexible(child: Text(period, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12))),
                            ]),
                          ],
                        ]),
                      ),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: FadeSlideIn(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (isStaff) const HomeCelebrations(),
              if (isStaff && profile.can('admin.overview')) const _AdminStats(),
              if (isStaff && profile.isAdmin) const TermOverdueBanner(),
              if (isStaff) const ScoreLockBanner(),
              const SyncBanner(),
              if (isStaff) const _SetupBanner(),
              if (isStaff && !profile.isAdmin) const _RulesNotice(),
              if (isStaff && !profile.isAdmin) const _DutyCard(),
              if (isStaff && profile.isAdmin) const PlatformNotice(),
              if (isStaff && !profile.isAdmin && profile.can('attendance.mark'))
                const _TeacherStats(),
              if (quick.isNotEmpty && !(isStaff && profile.isAdmin) && profile.type != 'parent' && profile.type != 'student') ...[
                const SectionTitle('Quick actions'),
                Row(children: [
                  for (var i = 0; i < 4; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: i < quick.length
                          ? _QuickAction(tile: quick[i], color: accentAt(i), isStaff: isStaff)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ]),
              ],
              if (profile.type == 'parent')
                const ParentHome()
              else if (profile.type == 'student')
                const StudentHome()
              else if (isStaff && profile.isAdmin)
                const AdminHubs()
              else if (tiles.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 32),
                  child: Center(
                    child: Text(
                      profile.type == 'staff'
                          ? 'Nothing is available for this account yet.'
                          : 'The ${profile.type == 'parent' ? 'parent' : 'student'} portal is coming soon to the app. For now, please use the school website.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else ...[
                const SectionTitle('All features'),
                GridView.count(
                  crossAxisCount: 4,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.82,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (var i = 0; i < tiles.length; i++)
                      _TileCard(tiles[i], color: accentAt(i), isStaff: isStaff),
                  ],
                ),
                if (!isStaff)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: Text(
                      'More of the ${profile.type == 'parent' ? 'parent' : 'student'} portal is coming soon to the app. For now, please use the school website.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ])),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final _Tile tile;
  final Color color;
  final bool isStaff;
  const _QuickAction({required this.tile, required this.color, required this.isStaff});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _openTile(context, tile, isStaff),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          BadgeFor(group: 'items', name: tile.label, child: ColorTile(tile.icon, color: color, size: 58)),
          const SizedBox(height: 6),
          _FixedLabel(
            _shortLabels[tile.cap] ?? tile.label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.2),
          ),
        ]),
      ),
    );
  }
}

class _TileCard extends StatelessWidget {
  final _Tile tile;
  final Color color;
  final bool isStaff;
  const _TileCard(this.tile, {required this.color, this.isStaff = false});

  @override
  Widget build(BuildContext context) {
    final ready = _screenFor(tile, isStaff) != null;
    return PremiumCorner(title: tile.label, child: Opacity(
      opacity: ready ? 1 : 0.6,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openTile(context, tile, isStaff),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                BadgeFor(group: 'items', name: tile.label, child: ColorTile(tile.icon, color: color, size: 40)),
                const SizedBox(height: 6),
                _FixedLabel(
                  tile.label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600, height: 1.15),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
  }
}

/// Four numbers for the admin, from the same call as the School overview screen.
class _AdminStats extends ConsumerWidget {
  const _AdminStats();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(_adminSummaryProvider);
    return data.maybeWhen(
      data: (d) {
        void open() => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const AdminOverviewScreen()));
        final items = [
          (Icons.groups, 'Students', '${_num(d['students']).toInt()}'),
          (Icons.school, 'Teachers', '${_num(d['teachers']).toInt()}'),
          (Icons.fact_check, 'Present today', '${_num(d['present_today']).toInt()}'),
          (Icons.payments, 'Collected today', naira(_num(d['income_today']))),
        ];
        // The cards float over the lower edge of the header, as in the design mockup.
        return Transform.translate(
          offset: const Offset(0, -30),
          child: Padding(
          padding: const EdgeInsets.only(bottom: 0),
          child: SizedBox(
          height: 72,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => SizedBox(
              width: 150,
              child: StatTile(icon: items[i].$1, label: items[i].$2, value: items[i].$3, color: accentAt(i), onTap: open),
            ),
          ),
          ),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

/// How many classes this teacher takes, and how many students are in them.
class _TeacherStats extends ConsumerWidget {
  const _TeacherStats();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(_myClassesProvider);
    return data.maybeWhen(
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        var students = 0;
        for (final c in list) {
          students += _num(c['student_count']).toInt();
        }
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 70,
                child: StatTile(
                    icon: Icons.class_,
                    label: 'My classes',
                    value: '${list.length}',
                    color: accentAt(0)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 70,
                child: StatTile(
                    icon: Icons.groups,
                    label: 'My students',
                    value: '$students',
                    color: accentAt(1)),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in list)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.class_outlined, size: 16, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 6),
                  Text('${c['name']}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Theme.of(context).colorScheme.primary)),
                ]),
              ),
          ]),
        ]),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

/// Duties the admin set on the duty roster for this person: the current day, week or month, and the next ones.
class _DutyCard extends ConsumerWidget {
  const _DutyCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(_myDutyProvider);
    return data.maybeWhen(
      data: (d) {
        final now = ((d['now'] as List?) ?? const []).map((e) => '$e').toList();
        final up = ((d['upcoming'] as List?) ?? const []).whereType<Map>().toList();
        if (now.isEmpty && up.isEmpty) return const SizedBox.shrink();
        final cs = Theme.of(context).colorScheme;
        final t = Theme.of(context).textTheme;
        final freq = '${d['frequency'] ?? 'weekly'}';
        final when = freq == 'daily' ? 'today' : (freq == 'monthly' ? 'this month' : 'this week');
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyDutiesScreen())),
              child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  ColorTile(Icons.assignment_ind_outlined, color: now.isNotEmpty ? cs.primary : cs.outline, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('My duty $when', style: t.labelMedium),
                      const SizedBox(height: 2),
                      Text(
                        now.isNotEmpty ? now.join(', ') : 'No duty $when',
                        style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      if ('${d['period_range'] ?? ''}'.isNotEmpty)
                        Text('${d['period_label'] ?? ''}  |  ${d['period_range']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ]),
                  ),
                  Icon(Icons.chevron_right, color: cs.outline),
                ]),
                if (up.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Divider(height: 1, color: cs.outlineVariant),
                  const SizedBox(height: 8),
                  Text('Coming up', style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  for (final u in up)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(children: [
                        Expanded(
                          child: Text('${u['label']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        Flexible(
                          child: Text(((u['duties'] as List?) ?? const []).join(', '),
                              textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis),
                        ),
                      ]),
                    ),
                ],
              ]),
            ),
            ),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

/// Shown to non-admin staff when the school has rules they have not acknowledged yet.
final _rulesPendingProvider = FutureProvider.autoDispose<bool>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  try {
    final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'staff-rules') as Map);
    final rules = (d['rules'] as List?) ?? const [];
    return rules.isNotEmpty && d['acknowledged_at'] == null;
  } catch (_) {
    return false;
  }
});

class _RulesNotice extends ConsumerWidget {
  const _RulesNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(_rulesPendingProvider);
    return pending.maybeWhen(
      data: (needs) {
        if (!needs) return const SizedBox.shrink();
        final cs = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            color: cs.tertiaryContainer,
            child: ListTile(
              leading: Icon(Icons.gavel, color: cs.onTertiaryContainer),
              title: Text('Please read the school rules', style: TextStyle(color: cs.onTertiaryContainer)),
              subtitle: Text('Open Rules and regulations and tap to acknowledge.', style: TextStyle(color: cs.onTertiaryContainer)),
              trailing: Icon(Icons.chevron_right, color: cs.onTertiaryContainer),
              onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StaffRulesScreen()));
                ref.invalidate(_rulesPendingProvider);
              },
            ),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

/// Shown to staff while the school still has setup steps to finish.
class _SetupBanner extends ConsumerWidget {
  const _SetupBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(setupStatusProvider);
    return status.maybeWhen(
      data: (s) {
        if (!s.available || s.complete) return const SizedBox.shrink();
        final left = s.steps.where((e) => !e.done).length;
        final cs = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            color: cs.tertiaryContainer,
            child: ListTile(
              leading: Icon(Icons.checklist, color: cs.onTertiaryContainer),
              title: Text('Finish setting up the school',
                  style: TextStyle(color: cs.onTertiaryContainer)),
              subtitle: Text('$left step${left == 1 ? '' : 's'} left',
                  style: TextStyle(color: cs.onTertiaryContainer)),
              trailing: Icon(Icons.chevron_right, color: cs.onTertiaryContainer),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const SetupScreen())),
            ),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

// ---------------------------------------------------------------------------
// More tab
// ---------------------------------------------------------------------------

class _MoreTab extends ConsumerWidget {
  final List<_Tile> tiles;
  const _MoreTab({required this.tiles});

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
    final p = app.profile!;
    final school = app.school;
    final ctrl = ref.read(appProvider.notifier);
    final isStaff = p.type == 'staff';
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    Future<void> run(Future<void> Function() action) async {
      Navigator.of(context).popUntil((r) => r.isFirst);
      await action();
    }

    Widget head(IconData icon, String text) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
          child: Row(children: [
            ColorTile(icon, color: cs.primary, size: 30),
            const SizedBox(width: 10),
            Text(text, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(width: 10),
            Expanded(child: Container(height: 1.5, decoration: BoxDecoration(gradient: LinearGradient(colors: [cs.primary.withValues(alpha: 0.35), cs.primary.withValues(alpha: 0)])))),
          ]),
        );

    Widget row(IconData icon, Color color, String title, VoidCallback onTap, {String? subtitle}) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(children: [
              ColorTile(icon, color: color, size: 42),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700, fontSize: 15)),
                  if (subtitle != null) Text(subtitle, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              const SizedBox(width: 8),
              const ChevronPill(),
            ]),
          ),
        );

    Widget divider() => Divider(height: 1, indent: 70, endIndent: 14, color: cs.outlineVariant.withValues(alpha: 0.5));

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        CurvedHeader(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 50),
          curve: 26,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(18)),
                  child: const Icon(Icons.grid_view_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('More', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.1)),
                    const SizedBox(height: 2),
                    const Text('Manage your account, school and app settings', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: FadeSlideIn(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // The profile card floats over the lower edge of the header.
              Transform.translate(
                offset: const Offset(0, -26),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: cs.primary, width: 2.5)),
                        child: PersonAvatar(photoUrl: p.photoUrl, name: p.name, radius: 34),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 18)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(gradient: brandGradient(cs), borderRadius: BorderRadius.circular(20)),
                            child: Text(p.roleLabel, style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w700, fontSize: 12)),
                          ),
                          const SizedBox(height: 6),
                          if (p.regNumber != null && p.regNumber!.isNotEmpty) _info(context, Icons.badge_outlined, p.regNumber!),
                          if (p.email != null && p.email!.isNotEmpty) _info(context, Icons.mail_outline, p.email!),
                          if (p.phone != null && p.phone!.isNotEmpty) _info(context, Icons.phone_outlined, p.phone!),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
              if (school != null)
                Transform.translate(
                  offset: const Offset(0, -12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: brandGradient(cs),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 8))],
                    ),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                        child: SchoolLogo(url: school.logoUrl, size: 52),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(school.name.toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, height: 1.2)),
                          const SizedBox(height: 3),
                          Text('School code: ${school.code}', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              head(Icons.desktop_windows_rounded, 'Display'),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      ColorTile(Icons.palette, color: accentAt(3), size: 42),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Theme', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700, fontSize: 15)),
                          Text('Applies on this phone only.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4, vertical: 10)),
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const [
                          ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto, size: 18), label: _OneLine('System')),
                          ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined, size: 18), label: _OneLine('Light')),
                          ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined, size: 18), label: _OneLine('Dark')),
                        ],
                        selected: {ref.watch(themeModeProvider)},
                        onSelectionChanged: (v) => ref.read(themeModeProvider.notifier).set(v.first),
                      ),
                    ),
                  ]),
                ),
              ),
              head(Icons.person, 'Account'),
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  if (isStaff) ...[
                    row(Icons.notifications, accentAt(2), 'Notifications',
                        () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()))),
                    divider(),
                  ],
                  row(Icons.download_done, accentAt(1), 'Recent downloads',
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DownloadsScreen())),
                      subtitle: 'Reports, ID cards and files you saved'),
                  divider(),
                  row(Icons.lock_outline, accentAt(2), 'Change password',
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen()))),
                  divider(),
                  row(Icons.swap_horiz, accentAt(3), 'Change school', () async {
                    if (await _confirm(context, 'Change school?', 'You will be signed out and asked for a new school code.', 'Change')) {
                      if (context.mounted) await run(() => ctrl.changeSchool());
                    }
                  }),
                  divider(),
                  row(Icons.logout, const Color(0xFFE5484D), 'Sign out', () async {
                    if (await _confirm(context, 'Sign out?', 'You will need to sign in again on this phone.', 'Sign out')) {
                      if (context.mounted) await run(() => ctrl.logout());
                    }
                  }),
                  divider(),
                  row(Icons.devices, const Color(0xFFD64545), 'Sign out on all devices', () async {
                    if (await _confirm(context, 'Sign out everywhere?', 'Every phone signed in to your account will be signed out.', 'Sign out all')) {
                      if (context.mounted) await run(() => ctrl.logout(all: true));
                    }
                  }),
                ]),
              ),
              if (tiles.isNotEmpty && !(isStaff && p.isAdmin)) ...[
                head(Icons.apps, 'Features'),
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (var i = 0; i < tiles.length; i++) ...[
                      if (i > 0) divider(),
                      row(tiles[i].icon, accentAt(i), tiles[i].label, () => _openTile(context, tiles[i], isStaff),
                          subtitle: _screenFor(tiles[i], isStaff) == null ? 'Coming soon' : null),
                    ],
                  ]),
                ),
              ],
            ]),
          ),
        ),
      ],
    );
  }
}

/// One line of text that shrinks to fit instead of breaking in the middle of a word.
class _OneLine extends StatelessWidget {
  final String text;
  const _OneLine(this.text);
  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false));
}

/// A label that always takes the height of two lines, so a one-line and a two-line label leave the
/// icon above it in exactly the same place. A single long word is made smaller rather than split.
class _FixedLabel extends StatelessWidget {
  final String text;
  final TextStyle? style;
  const _FixedLabel(this.text, {this.style});

  @override
  Widget build(BuildContext context) {
    final base = style ?? const TextStyle(fontSize: 12);
    final fs = base.fontSize ?? 12;
    final longest = text.split(RegExp(r'\s+')).fold<int>(0, (m, w) => w.length > m ? w.length : m);
    final size = longest > 10 ? fs * 0.86 : fs;
    final lineHeight = MediaQuery.textScalerOf(context).scale(size) * (base.height ?? 1.2);
    return SizedBox(
      height: lineHeight * 2 + 2,
      width: double.infinity,
      child: Align(
        alignment: Alignment.topCenter,
        child: Text(text, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: base.copyWith(fontSize: size)),
      ),
    );
  }
}
