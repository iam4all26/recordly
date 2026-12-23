import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira, DebtorsScreen;
import 'receipt_screen.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A field that looks like the other selectors and opens the date picker.
class _DateField extends StatelessWidget {
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  const _DateField({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2015),
          lastDate: DateTime.now().add(const Duration(days: 366)),
        );
        if (d != null) onChanged(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20)),
        child: Text(_iso(value)),
      ),
    );
  }
}

/// Every payment taken on one day, split into cash and bank/online. Admin and bursar.
class DailyCollectionScreen extends ConsumerStatefulWidget {
  const DailyCollectionScreen({super.key});

  @override
  ConsumerState<DailyCollectionScreen> createState() => _DailyCollectionScreenState();
}

class _DailyCollectionScreenState extends ConsumerState<DailyCollectionScreen> {
  DateTime _date = DateTime.now();
  int? _classId;
  List<Map<String, dynamic>> _classes = [], _rows = [];
  num _total = 0, _cash = 0, _transfer = 0;
  bool _loading = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final o = Map<String, dynamic>.from(await _ctrl.cachedGet('fees/options') as Map);
      _classes = _maps(o['classes']);
    } catch (_) {}
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('fees/daily',
          query: {'date': _iso(_date), if (_classId != null) 'class_id': _classId}) as Map);
      _rows = _maps(d['payments']);
      _total = (d['total'] as num?) ?? 0;
      _cash = (d['cash'] as num?) ?? 0;
      _transfer = (d['transfer'] as num?) ?? 0;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Widget _kpi(String label, String value, IconData icon, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Column(children: [
            Icon(icon, color: c, size: 26),
            const SizedBox(height: 6),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            Text(label, textAlign: TextAlign.center, maxLines: 1, style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      );

  Widget _coin(double size) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFD54A), Color(0xFFF59E0B)]),
          boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: Container(
          width: size * 0.78,
          height: size * 0.78,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFFF2B8), width: 2)),
          child: Text('\u20A6', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * 0.46)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        CurvedHeader(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
          curve: 24,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Material(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.of(context).maybePop(),
                    child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(child: Text('Daily Collection', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
                Container(
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: PdfButton(color: Colors.white, 
                    path: 'fees/daily/pdf',
                    dialogTitle: 'Save daily collection',
                    query: () => {'date': _iso(_date), if (_classId != null) 'class_id': _classId},
                  ),
                ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: _DateField(label: 'Date', value: _date, onChanged: (d) {
                    _date = d;
                    _load();
                  }),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PickCard<int?>(
                    value: _classId,
                    label: 'Class',
                    icon: Icons.groups_outlined,
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('All classes')),
                      ..._classes.map((c) => DropdownMenuItem<int?>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))),
                    ],
                    onChanged: (v) {
                      _classId = v;
                      _load();
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
              else ...[
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
                  decoration: BoxDecoration(
                    gradient: brandGradient(cs),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.savings_outlined, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(naira(_total), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800))),
                        const Text('Total collected', style: TextStyle(color: Colors.white70)),
                      ]),
                    ),
                    _coin(44),
                    Transform.translate(offset: const Offset(-14, 12), child: _coin(34)),
                  ]),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  _kpi('Cash in hand', naira(_cash), Icons.payments_outlined, const Color(0xFF1E9E5A)),
                  const SizedBox(width: 10),
                  _kpi('Bank / online', naira(_transfer), Icons.credit_card, cs.primary),
                  const SizedBox(width: 10),
                  _kpi('Payments', '${_rows.length}', Icons.receipt_long_outlined, cs.primary),
                ]),
                const SizedBox(height: 18),
                Text('Payments (${_rows.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                if (_rows.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No payments on this day.', style: TextStyle(color: cs.onSurfaceVariant)))),
                for (final r in _rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: r['receipt_number'] == null
                          ? null
                          : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(number: (r['receipt_number'] as num).toInt()))),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                        ),
                        child: Row(children: [
                          PersonAvatar(name: '${r['student']}', radius: 21, studentId: int.tryParse('${r['student_id']}')),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${r['student']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text(
                                ['${r['class_name']}', if ('${r['method']}'.isNotEmpty) '${r['method']}'].where((e) => e.isNotEmpty).join('  ·  '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                              ),
                              if ('${r['time']}'.length >= 16)
                                Row(children: [
                                  Icon(Icons.schedule, size: 12, color: cs.onSurfaceVariant),
                                  const SizedBox(width: 3),
                                  Text('${r['time']}'.substring(11, 16), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                                ]),
                            ]),
                          ),
                          Text(naira(r['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                          if (r['receipt_number'] != null) Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                        ]),
                      ),
                    ),
                  ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Debtors for the current session and term (the list and class filter live in DebtorsScreen).
class DebtorsHubScreen extends ConsumerStatefulWidget {
  const DebtorsHubScreen({super.key});

  @override
  ConsumerState<DebtorsHubScreen> createState() => _DebtorsHubScreenState();
}

class _DebtorsHubScreenState extends ConsumerState<DebtorsHubScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    try {
      final o = Map<String, dynamic>.from(await ref.read(appProvider.notifier).cachedGet('fees/options') as Map);
      final s = (o['current_session_id'] as num?)?.toInt();
      final t = (o['current_term_id'] as num?)?.toInt();
      if (s == null || t == null) {
        setState(() => _error = 'Set the current session and term first (School settings).');
        return;
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => DebtorsScreen(sessionId: s, termId: t, classes: _maps(o['classes']))));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load. Check your connection.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          _auHeader(context, 'Debtors', 'Outstanding fees this term'),
          Expanded(
            child: _error != null ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)) : const Center(child: CircularProgressIndicator()),
          ),
        ]),
      );
}

const _categories = {
  'all': 'Everything',
  'fees': 'Fee payments',
  'reversals': 'Reversals',
  'debts': 'Debt recovered',
  'expenses': 'Expenses',
  'payroll': 'Payroll',
  'loans': 'Loans',
  'deductions': 'Deductions',
};

String _prettyAction(String a) =>
    a.toLowerCase().split('_').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');


Widget _auHeader(BuildContext context, String title, String subtitle) {
  return CurvedHeader(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
    curve: 24,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          Material(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.of(context).maybePop(),
              child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
        ]),
      ),
    ),
  );
}

/// Read-only school-wide finance log. Admin only.
class AuditLogScreen extends ConsumerStatefulWidget {
  const AuditLogScreen({super.key});

  @override
  ConsumerState<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends ConsumerState<AuditLogScreen> {
  late DateTime _start = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _end = DateTime.now();
  String _category = 'all';
  int? _actor;
  List<Map<String, dynamic>> _logs = [], _actors = [];
  bool _loading = true, _limited = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'fees/audit-log', query: {
        'start_date': _iso(_start),
        'end_date': _iso(_end),
        'category': _category,
        if (_actor != null) 'actor_id': _actor,
      }) as Map);
      _logs = _maps(d['logs']);
      _actors = _maps(d['actors']);
      _limited = d['limited'] == true;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Color _tone(String a, ColorScheme cs) {
    if (a.contains('REVERSED') || a.contains('DELETED')) return cs.error;
    if (a.contains('ADDED') || a.contains('RECOVERED') || a.contains('DISBURSED')) return Colors.green;
    return cs.primary;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(children: [
        _auHeader(context, 'Audit log', 'See a record of important actions in the system.'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              Row(children: [
                Expanded(child: _DateField(label: 'From', value: _start, onChanged: (d) { _start = d; _load(); })),
                const SizedBox(width: 10),
                Expanded(child: _DateField(label: 'To', value: _end, onChanged: (d) { _end = d; _load(); })),
              ]),
              const SizedBox(height: 12),
              PickCard<String>(
                label: 'Type',
                icon: Icons.filter_list,
                value: _category,
                items: _categories.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                onChanged: (v) {
                  _category = v ?? 'all';
                  _load();
                },
              ),
              const SizedBox(height: 10),
              PickCard<int?>(
                label: 'Done by',
                icon: Icons.person_outline,
                value: _actor,
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Everyone')),
                  ..._actors.map((a) => DropdownMenuItem<int?>(value: (a['id'] as num).toInt(), child: Text('${a['name']} (${a['role']})'))),
                ],
                onChanged: (v) {
                  _actor = v;
                  _load();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
              else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8, left: 4),
                  child: Text('${_logs.length} record${_logs.length == 1 ? '' : 's'}${_limited ? ' (showing the newest 300)' : ''}',
                      style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
                ),
                if (_logs.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No records for this filter.'))),
                for (final l in _logs)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: _tone('${l['action']}', cs).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                          child: Text(_prettyAction('${l['action']}'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _tone('${l['action']}', cs))),
                        ),
                        const Spacer(),
                        Text('${l['at']}'.length >= 16 ? '${l['at']}'.substring(0, 16) : '${l['at']}',
                            style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      ]),
                      const SizedBox(height: 10),
                      if ('${l['subject']}'.isNotEmpty) Text('${l['subject']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      if (l['old_amount'] != null || l['new_amount'] != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${naira((l['old_amount'] as num?) ?? 0)}  ->  ${naira((l['new_amount'] as num?) ?? 0)}'
                            '${'${l['old_status']}'.isNotEmpty || '${l['new_status']}'.isNotEmpty ? '  (${l['old_status']} to ${l['new_status']})' : ''}',
                            style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700),
                          ),
                        ),
                      if ('${l['reason']}'.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('${l['reason']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        ),
                      const SizedBox(height: 8),
                      Text('By ${l['by']}${'${l['role']}'.isNotEmpty ? ' (${l['role']})' : ''}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ]),
                  ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}
