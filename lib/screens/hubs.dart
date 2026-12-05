import 'package:flutter/material.dart';
import 'admin_leaves_screen.dart';
import 'admin_overview_screen.dart';
import 'admit_student_screen.dart';
import 'attendance_screen.dart';
import 'comms_screens.dart';
import 'parent_sms_screens.dart';
import 'report_card_screens.dart';
import 'results_screens.dart';
import 'skills_screens.dart';
import 'expenses_screen.dart';
import 'fee_report_screen.dart';
import 'fees_hub_screens.dart';
import 'fee_setup_screens.dart';
import 'fees_screen.dart';
import 'lessons_screen.dart';
import 'loans_screens.dart';
import 'manage_staff_screen.dart';
import 'manage_students_screen.dart';
import 'notifications_screen.dart';
import 'pin_money_screens.dart';
import 'payroll_screens.dart';
import 'promote_students_screen.dart';
import 'scores_screen.dart';
import 'settings_calendar_screen.dart';
import 'settings_hub_screen.dart';
import 'salary_screen.dart';
import 'settings_payroll_screen.dart';
import 'settings_sessions_screen.dart';
import 'settings_sms_screen.dart';
import 'settings_structure_screen.dart';
import 'staff_attendance_screen.dart';
import 'staff_pay_screens.dart';
import 'assign_teachers_screen.dart';
import 'duty_roster_screen.dart';
import 'parents_screens.dart';
import 'timetable_screens.dart';
import 'pins_screen.dart';
import 'scheme_screens.dart';
import 'student_idcards_screen.dart';
import 'transcripts_screen.dart';
import 'students_extra_screens.dart';
import 'students_records_screen.dart';
import 'widgets.dart';

/// One page inside a hub. [build] is null while the page is not in the app yet.
class HubCard {
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget Function()? build;
  const HubCard(this.title, this.subtitle, this.icon, [this.build]);
  bool get ready => build != null;
}

/// A group of pages for one area of the school (same areas as the website's admin hub).
class Hub {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<HubCard> cards;
  const Hub(this.title, this.subtitle, this.icon, this.cards);
  int get readyCount => cards.where((c) => c.ready).length;
}

/// The admin hubs. Keep this list in step with the plan: a card gets a screen as soon as the feature is built.
final List<Hub> adminHubs = [
  Hub('Students', 'Admit, manage and follow your students', Icons.school, [
    HubCard('Admit a student', 'Register a new student and generate the first fees', Icons.person_add, () => const AdmitStudentScreen()),
    HubCard('Manage students', 'Edit details, photos, bulk upload and export', Icons.groups, () => const ManageStudentsScreen()),
    HubCard('Promote students', 'Move students to the next class', Icons.trending_up, () => const PromoteStudentsScreen()),
    HubCard('Graduate students', 'Graduate final-year students', Icons.workspace_premium, () => const StudentsRecordsScreen(initialTab: 0)),
    HubCard('Mark as left', 'Students who transferred or withdrew', Icons.logout, () => const StudentsRecordsScreen(initialTab: 1)),
    HubCard('Alumni and left students', 'See past students and re-admit them', Icons.history_edu, () => const StudentsRecordsScreen(initialTab: 2)),
    HubCard('Student attendance', 'Mark and review daily attendance', Icons.fact_check, () => const AttendanceScreen()),
    HubCard('Review applications', 'Approve or decline online admission requests', Icons.inbox, () => const ApplicationsScreen()),
    HubCard('Student overview', 'Class-by-class numbers at a glance', Icons.pie_chart, () => const StudentOverviewScreen()),
    HubCard('Parents', 'Manage parent accounts', Icons.family_restroom, () => const ParentsScreen()),
    HubCard('Student logins', 'Rename, move class or reset passwords', Icons.key, () => const StudentLoginsScreen()),
    HubCard('Prefects', 'Appoint and manage prefects', Icons.star, () => const PrefectsScreen()),
    HubCard('Student ID cards', 'Print student ID cards', Icons.badge, () => const StudentIdCardsScreen()),
  ]),
  Hub('Staff and payroll', 'Staff accounts, salaries, loans and leave', Icons.badge, [
    HubCard('Staff accounts', 'Add staff, roles, photos, ID cards, lock or disable', Icons.manage_accounts, () => const ManageStaffScreen()),
    HubCard('Leave requests', 'Approve staff leave', Icons.beach_access, () => const AdminLeavesScreen()),
    HubCard('Staff sign in', 'Sign in and out with your location', Icons.location_on, () => const StaffAttendanceScreen()),
    HubCard('Attendance locations', 'Where staff can sign in', Icons.pin_drop, () => const SettingsCalendarScreen()),
    HubCard('Salaries', 'Salary levels and each staff member\'s salary', Icons.wallet, () => const SalaryScreen()),
    HubCard('Deduction rules', 'Late, absence and misconduct deductions', Icons.rule, () => const SettingsPayrollScreen()),
    HubCard('Run payroll', 'Calculate and approve monthly pay', Icons.request_quote, () => const PayrollScreen()),
    HubCard('Payroll details', 'Review each staff pay slip', Icons.description, () => const PayrollScreen(runMode: false)),
    HubCard('Loans', 'Approve staff loan requests', Icons.handshake, () => const LoansScreen()),
    HubCard('Loan payments', 'Pay out and track repayments', Icons.currency_exchange, () => const LoansScreen(payoutMode: true)),
    HubCard('Manual deductions', 'Add one-off deductions', Icons.remove_circle_outline, () => const ManualDeductionsScreen()),
    HubCard('Staff misconduct', 'Record misconduct that affects pay', Icons.warning_amber, () => const StaffMisconductScreen()),
    HubCard('Payroll calculator', 'Quick pay estimate for a salary level', Icons.calculate, () => const PayrollCalculatorScreen()),
  ]),
  Hub('Fees and money', 'School fees, payments, debts and expenses', Icons.payments, [
    HubCard('Collect fees', 'Record a payment and print a receipt', Icons.payments, () => const FeesScreen()),
    HubCard('Fee reports', 'Totals and payment reports', Icons.bar_chart, () => const FeeReportScreen()),
    HubCard('Expenses', 'Record what the school spends', Icons.account_balance_wallet, () => const ExpensesScreen()),
    HubCard('Set up fees', 'Fees and levies for each section and term', Icons.tune, () => const SetUpFeesScreen()),
    HubCard('Assign fees', 'Add extra charges to chosen students', Icons.request_page, () => const AssignFeesScreen()),
    HubCard('Daily collection', "Today's payments in one list", Icons.today, () => const DailyCollectionScreen()),
    HubCard('Debtors', 'Students who still owe fees', Icons.person_search, () => const DebtorsHubScreen()),
    const HubCard('Student ledger', 'Full money history of one student', Icons.menu_book),
    HubCard('Bank payments', 'Check bank transfer receipts from parents', Icons.account_balance, () => const BankPaymentsScreen()),
    HubCard('Result PIN fees', 'Fees for result checking PINs', Icons.confirmation_number, () => const PinFeesScreen()),
    HubCard('Audit log', 'Who changed what in finance', Icons.fact_check_outlined, () => const AuditLogScreen()),
  ]),
  Hub('Academic', 'Sessions, terms, the school calendar and holidays', Icons.calendar_month, [
    HubCard('Session and term', 'Create sessions and set the current term', Icons.calendar_month, () => const SettingsSessionsScreen()),
    HubCard('Holidays and calendar', 'School holidays and attendance locations', Icons.event, () => const SettingsCalendarScreen()),
  ]),
  Hub('Classes and timetable', 'Classes, subjects, teachers, lessons and timetable', Icons.class_, [
    HubCard('Sections, classes and subjects', 'Set up how the school is organised', Icons.account_tree, () => const SettingsStructureScreen()),
    HubCard('Lesson notes', "Teachers' lesson notes", Icons.menu_book, () => const LessonsScreen()),
    HubCard('Assign teachers', 'Who teaches which subject each term', Icons.person_pin, () => const AssignTeachersScreen()),
    HubCard('Timetable', 'View, check and set up the timetable', Icons.table_chart, () => const TimetableScreen()),
    HubCard('Duty roster', 'Teacher duty assignments', Icons.assignment_ind, () => const DutyRosterScreen()),
  ]),
  Hub('Exams and results', 'Scores, report sheets and CBT exams', Icons.assignment, [
    HubCard('Enter scores', 'Type scores for one subject', Icons.edit_note, () => const ScoresScreen()),
    HubCard('View scores', 'Check scores that were entered', Icons.visibility, () => const ViewScoresScreen()),
    HubCard('Broadsheet', 'Whole-class results on one sheet', Icons.table_chart, () => const BroadsheetScreen()),
    HubCard('Report sheets', 'Preview and save report cards as PDF', Icons.description, () => const ReportCardsScreen()),
    HubCard('Report settings', 'Resumption date, next term fees and what to show', Icons.tune, () => const ReportSettingsScreen()),
    HubCard('Skills and behaviour', 'Rate character traits and practical skills', Icons.emoji_people, () => const SkillsScreen()),
    HubCard('Top students', 'Best performers by class', Icons.emoji_events, () => const TopStudentsScreen()),
    HubCard('Result PINs', 'Generate and manage result checking PINs', Icons.pin, () => const PinsScreen()),
    HubCard('Transcripts', 'Print a student transcript', Icons.article, () => const TranscriptsScreen()),
    const HubCard('CBT exams', 'Create and schedule computer-based exams', Icons.computer),
    HubCard('Scheme of work', 'Weekly topics for each subject', Icons.checklist, () => const SchemeScreen()),
  ]),
  Hub('Messages and SMS', 'Talk to parents and staff', Icons.chat, [
    HubCard('Notifications', 'Alerts sent to you', Icons.notifications, () => const NotificationsScreen()),
    HubCard('SMS settings', 'Sender name, balance, test message', Icons.sms, () => const SettingsSmsScreen()),
    HubCard('Announcements', 'Broadcast to parents and students', Icons.campaign, () => const AnnouncementsScreen()),
    HubCard('Send bulk SMS', 'Text many parents at once', Icons.send, () => const BulkSmsScreen()),
    HubCard('SMS history', 'Messages already sent', Icons.history, () => const SmsHistoryScreen()),
    HubCard('Buy SMS units', 'Top up your SMS balance', Icons.shopping_cart, () => const BuySmsScreen()),
    HubCard('Parent messages', 'Read messages from parents', Icons.mail, () => const ParentMessagesScreen()),
  ]),
  const Hub('Facilities', 'Hostel, transport, library, store and gate', Icons.domain, [
    HubCard('Hostel', 'Rooms and allocation', Icons.hotel),
    HubCard('Transport', 'Routes and subscriptions', Icons.directions_bus),
    HubCard('Library', 'Books and loans', Icons.local_library),
    HubCard('Store', 'Items, stock and sales', Icons.inventory_2),
    HubCard('Security gate', 'Gate entry and exit log', Icons.security),
  ]),
];

void openHubCard(BuildContext context, HubCard c) {
  final b = c.build;
  if (b == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${c.title} is coming soon.')));
    return;
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => b()));
}

/// The hubs section of the admin home: school overview, a search box, the hub cards and school settings.
class AdminHubs extends StatefulWidget {
  const AdminHubs({super.key});

  @override
  State<AdminHubs> createState() => _AdminHubsState();
}

class _AdminHubsState extends State<AdminHubs> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final q = _q.toLowerCase();
    final matches = <MapEntry<Hub, HubCard>>[];
    if (q.isNotEmpty) {
      for (final h in adminHubs) {
        for (final c in h.cards) {
          if ('${c.title} ${c.subtitle} ${h.title}'.toLowerCase().contains(q)) matches.add(MapEntry(h, c));
        }
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Manage your school'),
      TextField(
        controller: _search,
        onChanged: (v) => setState(() => _q = v.trim()),
        decoration: InputDecoration(
          hintText: 'Search a page, e.g. promote, payroll, staff',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _q.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _search.clear();
                    setState(() => _q = '');
                  },
                ),
        ),
      ),
      const SizedBox(height: 12),
      if (q.isNotEmpty) ...[
        if (matches.isEmpty)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing matches that. Try another word.')))
        else
          for (final m in matches)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  leading: AccentIcon(m.value.icon, color: accentAt(adminHubs.indexOf(m.key)), size: 40),
                  title: Text(m.value.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${m.key.title}${m.value.ready ? '' : '  |  Coming soon'}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openHubCard(context, m.value),
                ),
              ),
            ),
      ] else ...[
        Card(
          child: ListTile(
            leading: AccentIcon(Icons.dashboard, color: accentAt(5), size: 40),
            title: const Text('School overview', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Numbers for today at a glance'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminOverviewScreen())),
          ),
        ),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.82,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < adminHubs.length; i++) _HubTile(hub: adminHubs[i], color: accentAt(i)),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: AccentIcon(Icons.settings_applications, color: accentAt(1), size: 40),
            title: const Text('School settings', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Profile, session, SMS, payments, appearance', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsHubScreen())),
          ),
        ),
      ],
    ]);
  }
}

class _HubTile extends StatelessWidget {
  final Hub hub;
  final Color color;
  const _HubTile({required this.hub, required this.color});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HubScreen(hub: hub, color: color))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
            AccentIcon(hub.icon, color: color, size: 40),
            const SizedBox(height: 8),
            Text(hub.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text('${hub.readyCount} of ${hub.cards.length}', textAlign: TextAlign.center, maxLines: 1, style: t.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}

/// The pages of one hub: ready ones first, then the ones still to come.
class HubScreen extends StatelessWidget {
  final Hub hub;
  final Color color;
  const HubScreen({super.key, required this.hub, required this.color});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final ready = hub.cards.where((c) => c.ready).toList();
    final soon = hub.cards.where((c) => !c.ready).toList();
    Widget card(HubCard c) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Opacity(
          opacity: c.ready ? 1 : 0.6,
          child: Card(
            child: ListTile(
              leading: AccentIcon(c.icon, color: color, size: 42),
              title: Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(c.subtitle),
              trailing: c.ready
                  ? const Icon(Icons.chevron_right)
                  : Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: cs.outline.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                      child: Text('Soon', style: t.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
                    ),
              onTap: () => openHubCard(context, c),
            ),
          ),
        ));
    return Scaffold(
      appBar: AppBar(title: Text(hub.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Text(hub.subtitle, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          ),
          for (final c in ready) card(c),
          if (soon.isNotEmpty) ...[
            const SectionTitle('Coming soon'),
            for (final c in soon) card(c),
          ],
        ],
      ),
    );
  }
}
