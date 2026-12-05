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

  Widget _kpi(String label, num v, IconData icon, int i) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AccentIcon(icon, color: accentAt(i), size: 34),
              const SizedBox(height: 8),
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(naira(v), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Daily collection'), actions: [
        PdfButton(
          path: 'fees/daily/pdf',
          dialogTitle: 'Save daily collection',
          query: () => {'date': _iso(_date), if (_classId != null) 'class_id': _classId},
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _DateField(label: 'Date', value: _date, onChanged: (d) {
            _date = d;
            _load();
          }),
          const SizedBox(height: 12),
          PickField<int?>(
            value: _classId,
            decoration: const InputDecoration(labelText: 'Class'),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('All classes')),
              ..._classes.map((c) => DropdownMenuItem<int?>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))),
            ],
            onChanged: (v) {
              _classId = v;
              _load();
            },
          ),
          const SizedBox(height: 14),
          if (_error != null) ErrorBox(_error!),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else ...[
            Row(children: [_kpi('Total collected', _total, Icons.account_balance, 0), const SizedBox(width: 10), _kpi('Cash in hand', _cash, Icons.payments, 1)]),
            const SizedBox(height: 10),
            Row(children: [_kpi('Bank / online', _transfer, Icons.swap_horiz, 2), const SizedBox(width: 10), Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [AccentIcon(Icons.receipt_long, color: accentAt(3), size: 34), const SizedBox(height: 8), Text('${_rows.length}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)), Text('Payments', style: t.bodySmall)]))))]),
            const SizedBox(height: 14),
            if (_rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No payments on this day.'))),
            for (final r in _rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    title: Text('${r['student']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      '${r['class_name']}',
                      if ('${r['method']}'.isNotEmpty) '${r['method']}',
                      '${r['time']}'.length >= 16 ? '${r['time']}'.substring(11, 16) : '',
                    ].where((e) => e.isNotEmpty).join('  |  ')),
                    trailing: Text(naira(r['amount'] as num), style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
                    onTap: r['receipt_number'] == null
                        ? null
                        : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(number: (r['receipt_number'] as num).toInt()))),
                  ),
                ),
              ),
          ],
        ]),
      ),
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
        appBar: AppBar(title: const Text('Debtors')),
        body: _error != null ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)) : const Center(child: CircularProgressIndicator()),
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
      appBar: AppBar(title: const Text('Audit log')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            Expanded(child: _DateField(label: 'From', value: _start, onChanged: (d) { _start = d; _load(); })),
            const SizedBox(width: 10),
            Expanded(child: _DateField(label: 'To', value: _end, onChanged: (d) { _end = d; _load(); })),
          ]),
          const SizedBox(height: 12),
          PickField<String>(
            value: _category,
            decoration: const InputDecoration(labelText: 'Type'),
            items: _categories.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
            onChanged: (v) {
              _category = v ?? 'all';
              _load();
            },
          ),
          const SizedBox(height: 12),
          PickField<int?>(
            value: _actor,
            decoration: const InputDecoration(labelText: 'Done by'),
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
              child: Text('${_logs.length} record(s)${_limited ? ' (showing the newest 300)' : ''}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ),
            if (_logs.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No records for this filter.'))),
            for (final l in _logs)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: _tone('${l['action']}', cs).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                          child: Text(_prettyAction('${l['action']}'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _tone('${l['action']}', cs))),
                        ),
                        const Spacer(),
                        Text('${l['at']}'.length >= 16 ? '${l['at']}'.substring(0, 16) : '${l['at']}', style: t.bodySmall),
                      ]),
                      const SizedBox(height: 8),
                      if ('${l['subject']}'.isNotEmpty) Text('${l['subject']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (l['old_amount'] != null || l['new_amount'] != null)
                        Text('${naira((l['old_amount'] as num?) ?? 0)}  to  ${naira((l['new_amount'] as num?) ?? 0)}'
                            '${'${l['old_status']}'.isNotEmpty || '${l['new_status']}'.isNotEmpty ? '   (${l['old_status']} to ${l['new_status']})' : ''}'),
                      if ('${l['reason']}'.isNotEmpty) Text('${l['reason']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Text('By ${l['by']}${'${l['role']}'.isNotEmpty ? ' (${l['role']})' : ''}', style: t.bodySmall),
                    ]),
                  ),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}
