import 'premium_crown.dart';
import 'students_bulk_edit_screen.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'admin_leaves_screen.dart';
import 'blank_sheets_screen.dart';
import 'admin_overview_screen.dart';
import 'admit_student_screen.dart';
import 'admissions_receipts_screens.dart';
import 'store_ledger_screens.dart';
import 'documents_screens.dart';
import 'archive_gender_screens.dart';
import 'school_settings_screens.dart';
import 'comms_screens.dart';
import 'parent_sms_screens.dart';
import 'receipt_settings_screen.dart';
import 'printer_settings_screen.dart';
import 'find_receipt_screen.dart';
import 'report_card_screens.dart';
import 'results_screens.dart';
import 'skills_screens.dart';
import 'expenses_screen.dart';
import 'fee_report_screen.dart';
import 'fee_sms_screens.dart';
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
import 'staff_manual_attendance_screen.dart';
import 'staff_rules_screen.dart';
import 'parents_screens.dart';
import 'passport_manager_screen.dart';
import 'gate_log_screen.dart';
import 'timetable_screens.dart';
import 'pins_screen.dart';
import 'scheme_screens.dart';
import 'student_idcards_screen.dart';
import 'reports_screens.dart';
import 'transcripts_screen.dart';
import 'students_extra_screens.dart';
import 'students_records_screen.dart';
import 'attendance_tools_screens.dart';
import 'payroll_hub_screen.dart';
import 'ai_exam_screen.dart';
import 'badges.dart';
import 'qbank_screens.dart';
import 'question_bank_screen.dart';
import 'cbt_screens.dart';
import '../cbt_exam/cbt_activity_screen.dart';
import 'cbt_images_screen.dart';
import 'hostel_screens.dart';
import 'class_merge_screen.dart';
import 'session_tools_screens.dart';
import 'score_history_screen.dart';
import 'score_lock_screen.dart';
import 'transport_screens.dart';
import 'library_screens.dart';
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

/// Reports for the admin: money, staff and results in one place (also opened from the Reports button at the bottom of the home screen).
final Hub reportsHub = Hub('Reports', 'Financial summary, fees, staff attendance and results', Icons.insights, [
  HubCard('Financial summary', 'Collected, owing, expenses and profit, with a breakdown', Icons.stacked_bar_chart, () => const FinancialSummaryScreen()),
  HubCard('Fee reports', 'Totals, monthly collection and daily payments', Icons.bar_chart, () => const FeeReportScreen()),
  HubCard('Daily collection', "Today's payments in one list", Icons.today, () => const DailyCollectionScreen()),
  HubCard('Debtors', 'Students who still owe fees', Icons.person_search, () => const DebtorsHubScreen()),
  HubCard('Expenses', 'What the school spent this term', Icons.account_balance_wallet, () => const ExpensesScreen()),
  HubCard('Staff attendance', 'Who was present, late or absent', Icons.how_to_reg, () => const StaffAttendanceReportScreen()),
  HubCard('Payroll details', 'Review each staff pay slip', Icons.description, () => const PayrollScreen(runMode: false)),
]);

/// What the Reports button opens: the reports hub for the admin, the fee report for everyone else who may see fees.
class ReportsEntryScreen extends ConsumerWidget {
  const ReportsEntryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(appProvider).profile;
    if (p != null && p.isAdmin) return HubScreen(hub: reportsHub, color: Theme.of(context).colorScheme.primary);
    return const FeeReportScreen();
  }
}

/// The admin hubs. Keep this list in step with the plan: a card gets a screen as soon as the feature is built.
/// CBT for the admin and the ICT officer. Everything done here is recorded in the CBT activity log.
final Hub cbtHub = Hub('CBT', 'Computer-based exams: create, schedule, rules and live monitor', Icons.computer, [
  HubCard('CBT exams', 'Create exams, add questions, set rules and monitor', Icons.computer, () => const CbtExamsScreen()),
  HubCard('CBT schedule', 'Exam dates, times and availability', Icons.event, () => const CbtScheduleScreen()),
  HubCard('CBT activity', 'Who did what in CBT, and when', Icons.history, () => const CbtActivityScreen()),
  HubCard('Question pictures', 'Upload graphs and diagrams to use in questions', Icons.image_outlined, () => const CbtImagesScreen()),
]);

/// The CBT hub opened from the ICT officer's home screen.
class CbtHubEntry extends StatelessWidget {
  const CbtHubEntry({super.key});
  @override
  Widget build(BuildContext context) => HubScreen(hub: cbtHub, color: Theme.of(context).colorScheme.primary);
}

final List<Hub> adminHubs = [
  Hub('Students', 'Admit, manage and follow your students', Icons.school, [
    HubCard('Admit a student', 'Register a new student and generate the first fees', Icons.person_add, () => const AdmitStudentScreen()),
    HubCard('Manage students', 'Edit details, photos, bulk upload and export', Icons.groups, () => const ManageStudentsScreen()),
    HubCard('Bulk edit students', 'Fill parent phone, address or date of birth for many students at once', Icons.edit_note, () => const StudentsBulkEditScreen()),
    HubCard('Promote students', 'Move students to the next class', Icons.trending_up, () => const PromoteStudentsScreen()),
    HubCard('Graduate students', 'Graduate final-year students', Icons.workspace_premium, () => const StudentsRecordsScreen(initialTab: 0)),
    HubCard('Mark as left', 'Students who transferred or withdrew', Icons.logout, () => const StudentsRecordsScreen(initialTab: 1)),
    HubCard('Alumni and left students', 'See past students and re-admit them', Icons.history_edu, () => const StudentsRecordsScreen(initialTab: 2)),
    HubCard('Review applications', 'Approve or decline online admission requests', Icons.inbox, () => const ApplicationsScreen()),
    HubCard('Student overview', 'Class-by-class numbers at a glance', Icons.pie_chart, () => const StudentOverviewScreen()),
    HubCard('Parents', 'Manage parent accounts', Icons.family_restroom, () => const ParentsScreen()),
    HubCard('Student logins', 'Rename, move class or reset passwords', Icons.key, () => const StudentLoginsScreen()),
    HubCard('Prefects', 'Appoint and manage prefects', Icons.star, () => const PrefectsScreen()),
    HubCard('Student ID cards', 'Print student ID cards', Icons.badge, () => const StudentIdCardsScreen()),
    HubCard('Passport manager', 'Add or replace student passports', Icons.person_pin, () => const PassportManagerScreen()),
    HubCard('Smart gender sync', 'Fill in student gender from first names', Icons.auto_fix_high, () => const GenderSyncScreen()),
  ]),
  Hub('Staff and payroll', 'Staff accounts, salaries, loans and leave', Icons.badge, [
    HubCard('Staff accounts', 'Add staff, roles, photos, ID cards, lock or disable', Icons.manage_accounts, () => const ManageStaffScreen()),
    HubCard('Leave requests', 'Approve staff leave', Icons.beach_access, () => const AdminLeavesScreen()),
    HubCard('Staff sign in', 'Sign in and out with your location', Icons.location_on, () => const StaffAttendanceScreen()),
    HubCard('Attendance records', 'Who signed in, was late or absent, by term', Icons.fact_check, () => const StaffAttendanceReportScreen()),
    HubCard('Manual attendance', 'Mark or correct staff attendance for any day', Icons.edit_calendar, () => const StaffManualAttendanceScreen()),
    HubCard('Gate scanner', 'Scan staff ID cards to sign staff in or out', Icons.qr_code_scanner, () => const GateScannerScreen()),
    HubCard('Attendance rule', 'Block or flag staff who sign in outside the school', Icons.rule, () => const AttendanceRuleScreen()),
    HubCard('Rules and regulations', 'Staff rules and who has acknowledged them', Icons.gavel, () => const StaffRulesScreen()),
    HubCard('Duty roster', 'Teacher duty assignments', Icons.assignment_ind, () => const DutyRosterScreen()),
    HubCard('Payroll', 'Salaries, deductions, payroll and loans at a glance', Icons.account_balance_wallet_outlined, () => const PayrollHubScreen()),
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
    HubCard('Find receipt', 'Type a receipt number to see it and save the PDF', Icons.search, () => const FindReceiptScreen()),
    HubCard('Fee reports', 'Totals and payment reports', Icons.bar_chart, () => const FeeReportScreen()),
    HubCard('Expenses', 'Record what the school spends', Icons.account_balance_wallet, () => const ExpensesScreen()),
    HubCard('Set up fees', 'School fee for each section and term', Icons.tune, () => const SetUpFeesScreen()),
    HubCard('Receipt design', 'Choose how receipts look and the paper size', Icons.receipt_long, () => const ReceiptSettingsScreen()),
    HubCard('Receipt printer', 'Connect a Bluetooth receipt printer and print without another app', Icons.print_outlined, () => const PrinterSettingsScreen()),
    HubCard('Set up levies', 'Prices of each levy, per section and term', Icons.price_change, () => const SetUpFeesScreen(levies: true)),
    HubCard('Assign fees', 'Add extra charges to chosen students', Icons.request_page, () => const AssignFeesScreen()),
    HubCard('Daily collection', "Today's payments in one list", Icons.today, () => const DailyCollectionScreen()),
    HubCard('Debtors', 'Students who still owe fees', Icons.person_search, () => const DebtorsHubScreen()),
    HubCard('Track admissions', 'Levies paid by new students, per term', Icons.how_to_reg, () => const TrackAdmissionsScreen()),
    HubCard('Manual receipts', 'Print numbered receipt books to fill by hand', Icons.receipt, () => const ManualReceiptsScreen()),
    HubCard('Fee reminder SMS', 'Text parents who owe fees, with a message you can edit', Icons.sms, () => const FeeReminderSmsScreen()),
    HubCard('Student ledger', 'Store credit, hostel, transport and library debts', Icons.menu_book, () => const StudentLedgerScreen()),
    HubCard('Bank payments', 'Check bank transfer receipts from parents', Icons.account_balance, () => const BankPaymentsScreen()),
    HubCard('Result PIN fees', 'Fees for result checking PINs', Icons.confirmation_number, () => const PinFeesScreen()),
    HubCard('Audit log', 'Who changed what in finance', Icons.fact_check_outlined, () => const AuditLogScreen()),
  ]),
  reportsHub,
  Hub('Academic', 'Sessions, terms, the school calendar and holidays', Icons.calendar_month, [
    HubCard('Session and term', 'Create sessions and set the current term', Icons.calendar_month, () => const SettingsSessionsScreen()),
    HubCard('Carry to session', 'Give this session a class for every student', Icons.copy_all, () => const CarrySessionScreen()),
    HubCard('Move term scores', 'Make scores follow students moved to a new class', Icons.swap_horiz, () => const MoveTermScoresScreen()),
    HubCard('Move term to session', 'Fix a term that sits in the wrong session', Icons.drive_file_move_outline, () => const MoveTermSessionScreen()),
    HubCard('School calendar and holidays', 'Term dates on a calendar, and school holidays', Icons.event, () => const SettingsCalendarScreen()),
    HubCard('Document factory', 'Letter and form templates, printed as PDF', Icons.description_outlined, () => const DocumentsScreen()),
  ]),
  Hub('Classes and timetable', 'Classes, subjects, teachers, lessons and timetable', Icons.class_, [
    HubCard('Sections, classes and subjects', 'Set up how the school is organised', Icons.account_tree, () => const SettingsStructureScreen()),
    HubCard('Merge classes', 'Remove an old or duplicate class safely', Icons.merge_type, () => const ClassMergeScreen()),
    HubCard('Lesson notes', "Teachers' lesson notes", Icons.menu_book, () => const LessonsScreen()),
    HubCard('Scheme of work', 'Weekly topics for each subject', Icons.checklist, () => const SchemeScreen()),
    HubCard('Assign teachers', 'Who teaches which subject each term', Icons.person_pin, () => const AssignTeachersScreen()),
    HubCard('View timetable', 'See the school timetable', Icons.table_chart, () => const TimetableViewScreen()),
    HubCard('Build timetable', 'Set up the lessons of the timetable', Icons.construction, () => const TimetableBuildScreen()),
    HubCard('Check timetable', 'Clashes, shortfalls and a health score', Icons.fact_check, () => const TimetableCheckScreen()),
    HubCard('Timetable settings', 'Periods, days and breaks', Icons.tune, () => const TimetableSettingsScreen()),
  ]),
  Hub('Exams and results', 'Scores, report sheets and question banks', Icons.assignment, [
    HubCard('Enter scores', 'Type scores for one subject', Icons.edit_note, () => const ScoresScreen()),
    HubCard('View scores', 'Check scores that were entered', Icons.visibility, () => const ViewScoresScreen()),
    HubCard('Broadsheet', 'Whole-class results on one sheet', Icons.table_chart, () => const BroadsheetScreen()),
    HubCard('Report sheets', 'Preview and save report cards as PDF', Icons.description, () => const ReportCardsScreen()),
    HubCard('Score history', 'Who changed which score, and put marks back', Icons.history_edu, () => const ScoreHistoryScreen()),
    HubCard('Lock results', 'Stop all changes to scores, skills and behaviour for a term', Icons.lock_outline, () => const ScoreLockScreen()),
    HubCard('Report settings', 'Resumption date, next term fees and what to show', Icons.tune, () => const ReportSettingsScreen()),
    HubCard('Skills and behaviour', 'Rate character traits and practical skills', Icons.emoji_people, () => const SkillsScreen()),
    HubCard('Top students', 'Best performers by class', Icons.emoji_events, () => const TopStudentsScreen()),
    HubCard('Blank sheets', 'Blank report sheet, broadsheet and score sheet PDFs', Icons.print, () => const BlankSheetsScreen()),
    HubCard('Result PINs', 'Generate and manage result checking PINs', Icons.pin, () => const PinsScreen()),
    HubCard('Transcripts', 'Print a student transcript', Icons.article, () => const TranscriptsScreen()),
    HubCard('Archived reports', 'Report cards saved earlier, as PDF', Icons.archive, () => const ArchivedReportsScreen()),
    HubCard('AI exam generator', 'Make objective, theory or mixed exams with answers', Icons.auto_awesome, () => const AiExamScreen()),
    HubCard('Question bank', 'Saved AI exams: view, print or delete', Icons.history, () => const QuestionBankScreen()),
    HubCard('Review questions', 'Approve questions written by teachers', Icons.rule, () => const ReviewQuestionsScreen()),
    HubCard('Submit questions', 'Write questions yourself and add them to the bank', Icons.edit_note, () => const SubmitQuestionsScreen()),
  ]),
  cbtHub,
  Hub('Messages and SMS', 'Talk to parents and staff', Icons.chat, [
    HubCard('Notifications', 'Alerts sent to you', Icons.notifications, () => const NotificationsScreen()),
    HubCard('Announcements', 'Broadcast to parents and students', Icons.campaign, () => const AnnouncementsScreen()),
    HubCard('Send bulk SMS', 'Text many parents at once', Icons.send, () => const BulkSmsScreen()),
    HubCard('SMS history', 'Messages already sent', Icons.history, () => const SmsHistoryScreen()),
    HubCard('Buy SMS units', 'Top up your SMS balance', Icons.shopping_cart, () => const BuySmsScreen()),
    HubCard('Parent messages', 'Read messages from parents', Icons.mail, () => const ParentMessagesScreen()),
  ]),
  Hub('Facilities', 'Hostel, transport, library, store and gate', Icons.domain, [
    HubCard('Hostel', 'Rooms and allocation', Icons.hotel, () => const HostelScreen()),
    HubCard('Transport', 'Routes and subscriptions', Icons.directions_bus, () => const TransportScreen()),
    HubCard('Library', 'Books and loans', Icons.local_library, () => const LibraryScreen()),
    HubCard('Store', 'Items, stock and sales', Icons.inventory_2, () => const StoreScreen()),
    HubCard('Security gate', 'Gate entry and exit log', Icons.security, () => const GateLogScreen()),
  ]),
];

Future<void> openHubCard(BuildContext context, HubCard c) async {
  final b = c.build;
  if (b == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${c.title} is coming soon.')));
    return;
  }
  if (!await ensurePlan(context, c.title)) return;
  if (!context.mounted) return;
  markBadgeSeen(context, c.title);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => b())).then((_) => refreshBadges(context));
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
      Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [BoxShadow(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: TextField(
        controller: _search,
        onChanged: (v) => setState(() => _q = v.trim()),
        decoration: InputDecoration(
          filled: true,
          fillColor: Theme.of(context).cardTheme.color,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5)),
          hintText: 'Search students, fees, reports, etc...',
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
      )),
      const SizedBox(height: 16),
      if (q.isNotEmpty) ...[
        if (matches.isEmpty)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing matches that. Try another word.')))
        else
          for (final m in matches)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  leading: ColorTile(m.value.icon, color: accentAt(adminHubs.indexOf(m.key) + 1), size: 42),
                  title: PremiumTitle(m.value.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${m.key.title}${m.value.ready ? '' : '  |  Coming soon'}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openHubCard(context, m.value),
                ),
              ),
            ),
      ] else ...[
        _tileRows([
          (
            2,
            _GridTile(
              icon: Icons.dashboard,
              title: 'School overview',
              color: Theme.of(context).colorScheme.primary,
              featured: true,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminOverviewScreen())),
            ),
          ),
          for (var i = 0; i < adminHubs.length; i++)
            (
              1,
              BadgeFor(
                group: 'hubs',
                name: adminHubs[i].title,
                child: _GridTile(
                  icon: adminHubs[i].icon,
                  title: adminHubs[i].title,
                  color: accentAt(i + 1),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HubScreen(hub: adminHubs[i], color: accentAt(i + 1)))).then((_) => refreshBadges(context)),
                ),
              ),
            ),
          (
            1,
            _GridTile(
              icon: Icons.settings_applications,
              title: 'School settings',
              color: accentAt(1),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsHubScreen())),
            ),
          ),
        ]),
      ],
    ]);
  }
}

/// One square on the admin home: an area of the school, the overview, or the school settings.
class _GridTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;
  final bool featured;
  final VoidCallback onTap;
  const _GridTile({required this.icon, required this.title, required this.color, required this.onTap, this.featured = false});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    if (featured) {
      // The highlighted tile: the school's own gradient, white text.
      return Container(
        decoration: BoxDecoration(
          gradient: brandGradient(cs),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 8))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Icon(icon, color: Colors.white, size: 34),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: Text(title, maxLines: 2, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800, height: 1.15))),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                    child: const Icon(Icons.chevron_right, color: Colors.white, size: 20),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
            ColorTile(icon, color: color, size: 42),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.labelMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.15, fontSize: 11.5)),
          ]),
        ),
      ),
    );
  }
}

/// Lays tiles out on a four-column grid; each entry says how many columns it takes (1 or 2).
Widget _tileRows(List<(int, Widget)> items) {
  return LayoutBuilder(builder: (context, box) {
    const gap = 10.0;
    final col = (box.maxWidth - gap * 3) / 4;
    final rows = <Widget>[];
    var row = <(int, Widget)>[];
    var used = 0;
    void flush() {
      if (row.isEmpty) return;
      final kids = <Widget>[];
      for (final e in row) {
        if (kids.isNotEmpty) kids.add(const SizedBox(width: gap));
        kids.add(SizedBox(width: col * e.$1 + gap * (e.$1 - 1), child: e.$2));
      }
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: gap),
        child: SizedBox(height: 104, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: kids)),
      ));
      row = [];
      used = 0;
    }
    for (final e in items) {
      if (used + e.$1 > 4) flush();
      row.add(e);
      used += e.$1;
    }
    flush();
    return Column(children: rows);
  });
}

/// Three live figures per hub (GET admin/hub-stats). When they cannot be loaded the hub shows its page counts instead.
final _hubStatsProvider = StreamProvider.autoDispose<Map<String, dynamic>>((ref) async* {
  const key = 'hub_stats_cache_v1';
  Map<String, dynamic>? cached;
  try {
    final raw = ref.read(prefsProvider).getString(key);
    if (raw != null) {
      final d = jsonDecode(raw);
      if (d is Map) cached = Map<String, dynamic>.from(d);
    }
  } catch (_) {}
  if (cached != null) yield cached;
  try {
    final d = await ref.read(appProvider.notifier).authed('GET', 'admin/hub-stats');
    if (d is Map && d['stats'] is Map) {
      final m = Map<String, dynamic>.from(d);
      try {
        await ref.read(prefsProvider).setString(key, jsonEncode(m));
      } catch (_) {}
      yield m;
    } else if (cached == null) {
      yield <String, dynamic>{};
    }
  } catch (_) {
    if (cached == null) yield <String, dynamic>{};
  }
});

String _statValue(Map m) {
  final v = m['value'];
  if (m['kind'] == 'money') {
    final n = v is num ? v.toDouble() : (double.tryParse('$v') ?? 0);
    String c(double x, String u) => '${x.toStringAsFixed(x >= 100 || x == x.roundToDouble() ? 0 : 1)}$u';
    if (n >= 1e9) return '\u20A6${c(n / 1e9, 'B')}';
    if (n >= 1e6) return '\u20A6${c(n / 1e6, 'M')}';
    if (n >= 1e4) return '\u20A6${c(n / 1e3, 'K')}';
    return '\u20A6${n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (x) => ',')}';
  }
  if (v is num) return v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (x) => ',');
  return '$v';
}

IconData _statIcon(String k) {
  switch (k) {
    case 'people':
      return Icons.groups;
    case 'pending':
      return Icons.hourglass_top;
    case 'new':
      return Icons.person_add_alt_1;
    case 'leave':
      return Icons.beach_access;
    case 'money':
      return Icons.payments;
    case 'expense':
      return Icons.receipt_long;
    case 'calendar':
      return Icons.calendar_month;
    case 'holiday':
      return Icons.celebration;
    case 'class':
      return Icons.class_;
    case 'book':
      return Icons.menu_book;
    case 'score':
      return Icons.grading;
    case 'exam':
      return Icons.quiz;
    case 'sms':
      return Icons.sms;
    case 'announce':
      return Icons.campaign;
    case 'chat':
      return Icons.chat_bubble;
    case 'hotel':
      return Icons.hotel;
    case 'stock':
      return Icons.inventory_2;
    default:
      return Icons.bar_chart;
  }
}

/// The pages of one hub: a gradient header, a few figures, then one big row per page.
class HubScreen extends ConsumerWidget {
  final Hub hub;
  final Color color;
  const HubScreen({super.key, required this.hub, required this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(_hubStatsProvider);
    final liveStats = (statsAsync.valueOrNull?['stats'] is Map ? (statsAsync.valueOrNull!['stats'] as Map)[hub.title] : null) as List?;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final ready = hub.cards.where((c) => c.ready).toList();
    final soon = hub.cards.where((c) => !c.ready).toList();

    Widget stat(IconData icon, Color c, String value, String label) => Expanded(
          child: SizedBox(
            height: 112,
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  ColorTile(icon, color: c, size: 32),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 24,
                    width: double.infinity,
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(value, maxLines: 1, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    height: 28,
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 96),
                        child: Text(label, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: t.labelSmall),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );

    Widget card(HubCard c, int i) {
      final tint = i == 0 ? cs.primary : accentAt(i);
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: BadgeFor(
          group: 'items',
          name: c.title,
          child: Opacity(
          opacity: c.ready ? 1 : 0.6,
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => openHubCard(context, c),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                child: Row(children: [
                  ColorTile(c.icon, color: tint, size: 54),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      PremiumTitle(c.title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5), maxLines: 1),
                      const SizedBox(height: 2),
                      Text(c.subtitle, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.3)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  c.ready
                      ? const ChevronPill()
                      : Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: cs.outline.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                          child: Text('Soon', style: t.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
                        ),
                ]),
              ),
            ),
          ),
        ),
        ),
      );
    }

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // Header: deep gradient, back button, big title and a large faded picture of the hub.
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Container(
              decoration: BoxDecoration(
                gradient: brandGradient(cs),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
                child: Stack(children: [
                  Positioned(right: -30, top: -40, child: Container(width: 200, height: 200, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.09), shape: BoxShape.circle))),
                  Positioned(right: 18, bottom: 6, child: Icon(hub.icon, size: 120, color: Colors.white.withValues(alpha: 0.22))),
                  Positioned(right: 62, top: 56, child: Icon(hub.icon, size: 52, color: Colors.white.withValues(alpha: 0.9))),
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 26),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Material(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.of(context).maybePop(),
                            child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(hub.title, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.1)),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.only(right: 110),
                          child: Text(hub.subtitle, style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.35)),
                        ),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FadeSlideIn(
                child: statsAsync.isLoading
                    ? const SizedBox(height: 92)
                    : liveStats != null && liveStats.isNotEmpty
                        ? Row(children: [
                            for (var i = 0; i < liveStats.length; i++) ...[
                              if (i > 0) const SizedBox(width: 10),
                              stat(_statIcon('${(liveStats[i] as Map)['icon']}'), i == 0 ? cs.primary : accentAt(i), _statValue(liveStats[i] as Map), '${(liveStats[i] as Map)['label']}'),
                            ],
                          ])
                        : Row(children: [
                            stat(Icons.apps, cs.primary, '${hub.cards.length}', 'Pages'),
                            const SizedBox(width: 10),
                            stat(Icons.check_circle, accentAt(1), '${ready.length}', 'Ready'),
                            if (soon.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              stat(Icons.schedule, accentAt(2), '${soon.length}', 'Coming soon'),
                            ],
                          ]),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 12),
                child: Row(children: [
                  Container(width: 5, height: 20, decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 8),
                  Text('Manage ${hub.title}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ]),
              ),
              for (var i = 0; i < ready.length; i++) FadeSlideIn(index: i, child: card(ready[i], i)),
              if (soon.isNotEmpty) ...[
                const SectionTitle('Coming soon'),
                for (var i = 0; i < soon.length; i++) card(soon[i], ready.length + i),
              ],
            ]),
          ),
        ],
      ),
    );
  }
}
