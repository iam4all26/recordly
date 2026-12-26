import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import '../cbt_exam/cbt_exam_list.dart';
import 'fees_screen.dart' show naira;
import 'parent_attendance_screen.dart';
import 'parent_fees_screen.dart';
import 'parent_home.dart' show parentChildrenProvider;
import 'parent_payments_screen.dart';
import 'parent_results_screen.dart';
import 'parent_timetable_screen.dart';
import 'rk_kit.dart' show RkCard, RkPill, RkTile, RkEmpty;
import 'settings_calendar_screen.dart';
import 'student_bill_screen.dart';
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// The student's home (website student/dashboard.php): own class and fee status, then shortcuts to fees, payments, results,
/// attendance, timetable, extra charges and the school calendar. It uses the same server pages as the parent portal, limited to the student's own record.
class StudentHome extends ConsumerWidget {
  const StudentHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final async = ref.watch(parentChildrenProvider);
    return async.when(
      loading: () => const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator())),
      error: (e, _) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(children: [
          ErrorBox('$e'.contains('Exception') ? 'Could not load your details. Check your connection.' : '$e'),
          TextButton.icon(onPressed: () => ref.invalidate(parentChildrenProvider), icon: const Icon(Icons.refresh), label: const Text('Try again')),
        ]),
      ),
      data: (d) {
        final kids = (d['children'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        if (kids.isEmpty) return const RkEmpty('Your record could not be found. Please contact the school.', icon: Icons.person_off);
        final me = kids.first;
        final id = _n(me['id']).toInt();
        final name = '${me['name']}';
        final fee = me['fee'] is Map ? Map<String, dynamic>.from(me['fee'] as Map) : <String, dynamic>{};
        final total = _n(fee['total']).toDouble();
        final paid = _n(fee['paid']).toDouble();
        final balance = _n(fee['balance']).toDouble();
        final status = '${fee['status']}';
        final done = balance <= 0 && (total > 0 || status == 'scholarship' || status == 'paid');
        final pct = total > 0 ? (paid / total).clamp(0.0, 1.0) : (done ? 1.0 : 0.0);
        final period = [if ('${d['session']}'.isNotEmpty) '${d['session']}', if ('${d['term']}'.isNotEmpty) '${d['term']}'].join('  |  ');

        void open(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
        Widget link(IconData icon, int color, String title, String sub, VoidCallback onTap) => RkCard(
              margin: const EdgeInsets.only(bottom: 10),
              onTap: onTap,
              child: Row(children: [
                RkTile(icon, color: accentAt(color)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    Text(sub, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
                Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
              ]),
            );

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          RkCard(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            onTap: () => open(ParentFeesScreen(studentId: id, name: name)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PersonAvatar(photoUrl: me['photo_url'] as String?, name: name, radius: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text([if ('${me['class_name']}'.isNotEmpty) '${me['class_name']}', if ('${me['reg_number']}'.isNotEmpty) '${me['reg_number']}'].join('  |  '),
                        style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    if (period.isNotEmpty) Text(period, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
                done ? const RkPill('Paid', Colors.green) : RkPill(balance > 0 ? 'Owing' : 'No fee set', balance > 0 ? cs.error : cs.outline),
              ]),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: cs.surfaceContainerHighest, color: done ? Colors.green : cs.primary),
              ),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('Paid ${naira(paid)}', style: t.bodySmall),
                Text(balance > 0 ? 'Balance ${naira(balance)}' : 'Fee ${naira(total)}', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
              ]),
            ]),
          ),
          const SectionTitle('My school'),
          if (ref.watch(cbtCardProvider).maybeWhen(data: (v) => v, orElse: () => false))
            link(Icons.quiz, 5, 'CBT exams', 'Take your computer-based tests', () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CbtExamListScreen()));
              ref.invalidate(cbtCardProvider);
            }),
          link(Icons.payments, 2, 'School fees', balance > 0 ? 'Pay ${naira(balance)} online or by bank transfer' : 'Fee for this term', () => open(ParentFeesScreen(studentId: id, name: name))),
          link(Icons.description, 5, 'Results', 'Report sheets for each term', () => open(ParentResultsScreen(studentId: id))),
          link(Icons.fact_check, 4, 'Attendance', 'Days present, late and absent', () => open(ParentAttendanceScreen(studentId: id))),
          if ((d['features'] is Map) && (d['features'] as Map)['timetable'] == true)
            link(Icons.calendar_view_week, 6, 'Timetable', 'Your class timetable', () => open(ParentTimetableScreen(studentId: id))),
          link(Icons.receipt_long, 1, 'Payment history', 'Your payments and receipts', () => open(ParentPaymentsScreen(studentId: id))),
          link(Icons.account_balance_wallet, 0, 'Extra charges', 'Hostel, transport, store and library fines', () => open(const StudentBillScreen())),
          link(Icons.event, 3, 'School calendar', 'Term dates, holidays and weekly activities', () => open(const SettingsCalendarScreen(readOnly: true))),
        ]);
      },
    );
  }
}
