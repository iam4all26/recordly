import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models.dart';
import '../core/state.dart';
import 'attendance_screen.dart';
import 'leave_screen.dart';
import 'expenses_screen.dart';
import 'fee_report_screen.dart';
import 'fees_screen.dart';
import 'lessons_screen.dart';
import 'payslips_screen.dart';
import 'scores_screen.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
import 'sync_banner.dart';
import 'setup_screen.dart';
import 'staff_attendance_screen.dart';
import 'admin_overview_screen.dart';
import 'admin_leaves_screen.dart';
import 'admit_student_screen.dart';
import 'widgets.dart';

class _Tile {
  final String cap;
  final String label;
  final IconData icon;
  const _Tile(this.cap, this.label, this.icon);
}

/// The home menu is built from the capabilities the server returns.
/// Labels differ a little by account type; the order here is the order shown.
List<_Tile> _tilesFor(Profile p) {
  final parent = p.type == 'parent';
  final student = p.type == 'student';
  final all = <_Tile>[
    _Tile('admin.overview', 'School overview', Icons.dashboard),
    _Tile('students.view', parent ? 'My children' : (student ? 'My profile' : 'Students'), Icons.groups),
    _Tile('staff_attendance.mark', 'Staff sign in', Icons.location_on),
    _Tile('attendance.mark', 'Take attendance', Icons.fact_check),
    _Tile('attendance.view', 'Attendance', Icons.event_available),
    _Tile('scores.enter', 'Enter scores', Icons.edit_note),
    _Tile('scores.view', 'Results', Icons.assessment),
    _Tile('broadsheet.view', 'Broadsheet', Icons.table_chart),
    _Tile('timetable.view', 'Timetable', Icons.calendar_month),
    _Tile('lessons.view', 'Lessons', Icons.menu_book),
    _Tile('exams.take', 'Exams', Icons.quiz),
    _Tile('exams.manage', 'Manage exams', Icons.rule),
    _Tile('fees.collect', 'Collect fees', Icons.payments),
    _Tile('fees.view', 'Fees', Icons.receipt_long),
    _Tile('fees.reports', 'Fee reports', Icons.bar_chart),
    _Tile('expenses.manage', 'Expenses', Icons.account_balance_wallet),
    _Tile('payroll.manage', 'Payroll', Icons.request_quote),
    _Tile('me.payroll', 'My payslips', Icons.paid),
    _Tile('leave.request', 'My leave', Icons.event_busy),
    _Tile('leave.approve', 'Leave requests', Icons.beach_access),
    _Tile('students.admit', 'Admit student', Icons.person_add),
    _Tile('announcements.view', 'Announcements', Icons.campaign),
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
  // admins review leave on the website, so they do not get the request tile
  return all
      .where((t) => (t.cap.isEmpty ? p.type == 'staff' : p.can(t.cap)) && !(t.cap == 'leave.request' && p.isAdmin) && seen.add(t.label))
      .toList();
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final profile = app.profile;
    final school = app.school;
    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final tiles = _tilesFor(profile);
    final period = [
      if (profile.session != null) profile.session!,
      if (profile.term != null) profile.term!,
    ].join('  |  ');

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(children: [
          SchoolLogo(url: school?.logoUrl, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(school?.name ?? 'Recordly',
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ]),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(appProvider.notifier).refreshProfile();
          ref.invalidate(setupStatusProvider);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Text('Hello, ${profile.name}',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              [profile.roleLabel, if (period.isNotEmpty) period].join('  |  '),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            const SyncBanner(),
            if (profile.type == 'staff') const _SetupBanner(),
            if (tiles.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 32),
                child: Center(child: Text('Nothing is available for this account yet.')),
              )
            else
              GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [for (final t in tiles) _TileCard(t, isStaff: profile.type == 'staff')],
              ),
          ],
        ),
      ),
    );
  }
}

class _TileCard extends StatelessWidget {
  final _Tile tile;
  final bool isStaff;
  const _TileCard(this.tile, {this.isStaff = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Widget? screen;
          if (tile.cap == 'attendance.mark') screen = const AttendanceScreen();
          if (tile.cap == 'scores.enter') screen = const ScoresScreen();
          if (tile.cap.isEmpty && tile.label == 'Notifications') screen = const NotificationsScreen();
          if (tile.cap == 'lessons.view' && isStaff) screen = const LessonsScreen();
          if (tile.cap == 'me.payroll' && isStaff) screen = const PayslipsScreen();
          if (tile.cap == 'staff_attendance.mark' && isStaff) screen = const StaffAttendanceScreen();
          if (tile.cap == 'leave.request' && isStaff) screen = const LeaveScreen();
          if (tile.cap == 'admin.overview' && isStaff) screen = const AdminOverviewScreen();
          if (tile.cap == 'leave.approve' && isStaff) screen = const AdminLeavesScreen();
          if (tile.cap == 'students.admit' && isStaff) screen = const AdmitStudentScreen();
          if (tile.cap == 'fees.collect' && isStaff) screen = const FeesScreen();
          if (tile.cap == 'fees.reports' && isStaff) screen = const FeeReportScreen();
          if (tile.cap == 'expenses.manage' && isStaff) screen = const ExpensesScreen();
          if (screen != null) {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen!));
            return;
          }
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text('${tile.label} is coming soon.')));
        },
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(tile.icon, size: 30, color: cs.primary),
              const SizedBox(height: 8),
              Text(tile.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
        ),
      ),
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
          padding: const EdgeInsets.only(bottom: 16),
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
