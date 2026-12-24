import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'parent_attendance_screen.dart';
import 'parent_fees_screen.dart';
import 'parent_messages_screen.dart';
import 'parent_payments_screen.dart';
import 'parent_results_screen.dart';
import 'parent_timetable_screen.dart';
import 'rk_kit.dart' show RkCard, RkPill, RkTile, RkEmpty;
import 'settings_calendar_screen.dart';
import 'widgets.dart';

/// The parent's children with this term's fee figures (GET parent/children).
final parentChildrenProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final d = await ref.read(appProvider.notifier).authed('GET', 'parent/children');
  return Map<String, dynamic>.from(d as Map);
});

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// The parent's home: total balance, one card per child, and shortcuts. It sits inside the home screen's list.
class ParentHome extends ConsumerWidget {
  const ParentHome({super.key});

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
          ErrorBox('$e'.contains('Exception') ? 'Could not load your children. Check your connection.' : '$e'),
          TextButton.icon(onPressed: () => ref.invalidate(parentChildrenProvider), icon: const Icon(Icons.refresh), label: const Text('Try again')),
        ]),
      ),
      data: (d) {
        final kids = (d['children'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        final totals = d['totals'] is Map ? Map<String, dynamic>.from(d['totals'] as Map) : <String, dynamic>{};
        final balance = _n(totals['balance']);
        final period = [if ('${d['session']}'.isNotEmpty) '${d['session']}', if ('${d['term']}'.isNotEmpty) '${d['term']}'].join('  |  ');
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          RkCard(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(18),
            child: Row(children: [
              RkTile(balance > 0 ? Icons.account_balance_wallet : Icons.verified, color: balance > 0 ? cs.error : Colors.green, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(balance > 0 ? 'Fees still to pay' : 'All fees are paid', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  Text(balance > 0 ? naira(balance) : naira(_n(totals['paid'])),
                      style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: balance > 0 ? cs.error : Colors.green)),
                  if (period.isNotEmpty) Text(period, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
            ]),
          ),
          const SectionTitle('My children'),
          if (kids.isEmpty) const RkEmpty('No child is linked to your account yet. Please contact the school.', icon: Icons.family_restroom),
          for (var i = 0; i < kids.length; i++) _ChildCard(kids[i], i),
          const SizedBox(height: 6),
          const SectionTitle('Quick links'),
          RkCard(
            margin: const EdgeInsets.only(bottom: 10),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ParentMessagesScreen()));
              ref.invalidate(parentUnreadProvider);
            },
            child: Row(children: [
              RkTile(Icons.mail_outline, color: accentAt(1)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Messages', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text('Messages from the school and your replies', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              if ((ref.watch(parentUnreadProvider).valueOrNull ?? 0) > 0)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(20)),
                  child: Text('${ref.watch(parentUnreadProvider).valueOrNull}', style: TextStyle(color: cs.onPrimary, fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ]),
          ),
          RkCard(
            margin: const EdgeInsets.only(bottom: 10),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ParentAttendanceScreen(studentId: kids.isEmpty ? 0 : _n(kids.first['id']).toInt()))),
            child: Row(children: [
              RkTile(Icons.fact_check, color: accentAt(4)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Attendance', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text('Days present, late and absent', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ]),
          ),
          if ((d['features'] is Map) && (d['features'] as Map)['timetable'] == true)
            RkCard(
              margin: const EdgeInsets.only(bottom: 10),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ParentTimetableScreen(studentId: kids.isEmpty ? 0 : _n(kids.first['id']).toInt()))),
              child: Row(children: [
                RkTile(Icons.calendar_view_week, color: accentAt(6)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Timetable', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    Text('Your child\'s class timetable', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
                Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
              ]),
            ),
          RkCard(
            margin: const EdgeInsets.only(bottom: 10),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ParentResultsScreen(studentId: kids.isEmpty ? 0 : _n(kids.first['id']).toInt()))),
            child: Row(children: [
              RkTile(Icons.description, color: accentAt(5)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Results', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text('Report sheets for each term', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ]),
          ),
          RkCard(
            margin: const EdgeInsets.only(bottom: 10),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ParentPaymentsScreen())),
            child: Row(children: [
              RkTile(Icons.receipt_long, color: accentAt(2)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Payment history', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text('Every payment made for your children', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ]),
          ),
          RkCard(
            margin: const EdgeInsets.only(bottom: 10),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsCalendarScreen(readOnly: true))),
            child: Row(children: [
              RkTile(Icons.event, color: accentAt(3)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('School calendar', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text('Term dates, holidays and weekly activities', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text('Online card payment for parents is coming soon to the app. For now, please use the school website.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
          ),
        ]);
      },
    );
  }
}

class _ChildCard extends StatelessWidget {
  final Map<String, dynamic> kid;
  final int index;
  const _ChildCard(this.kid, this.index);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final fee = kid['fee'] is Map ? Map<String, dynamic>.from(kid['fee'] as Map) : <String, dynamic>{};
    final total = _n(fee['total']).toDouble();
    final paid = _n(fee['paid']).toDouble();
    final balance = _n(fee['balance']).toDouble();
    final status = '${fee['status']}';
    final done = balance <= 0 && (total > 0 || status == 'scholarship' || status == 'paid');
    final pct = total > 0 ? (paid / total).clamp(0.0, 1.0) : (done ? 1.0 : 0.0);
    return RkCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ParentFeesScreen(studentId: _n(kid['id']).toInt(), name: '${kid['name']}'))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          PersonAvatar(photoUrl: kid['photo_url'] as String?, name: '${kid['name']}', radius: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${kid['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              Text([if ('${kid['class_name']}'.isNotEmpty) '${kid['class_name']}', if ('${kid['reg_number']}'.isNotEmpty) '${kid['reg_number']}'].join('  |  '),
                  style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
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
    );
  }
}
