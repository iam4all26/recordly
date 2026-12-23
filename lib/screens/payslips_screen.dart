import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

String _money(num? v) {
  final n = (v ?? 0).toDouble();
  final neg = n < 0;
  final fixed = n.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0];
  final b = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) b.write(',');
    b.write(whole[i]);
  }
  return '${neg ? '-' : ''}₦$b.${parts[1]}';
}

String _niceDate(dynamic v) {
  final s = (v ?? '').toString();
  if (s.length < 10) return s;
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final mo = int.tryParse(s.substring(5, 7)) ?? 0;
  final d = int.tryParse(s.substring(8, 10)) ?? 0;
  if (mo < 1 || mo > 12) return s;
  return '${m[mo - 1]} $d, ${s.substring(0, 4)}';
}

class PayslipsScreen extends ConsumerStatefulWidget {
  const PayslipsScreen({super.key});

  @override
  ConsumerState<PayslipsScreen> createState() => _PayslipsScreenState();
}

class _PayslipsScreenState extends ConsumerState<PayslipsScreen> {
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _terms = [];
  List<Map<String, dynamic>> _payrolls = [];
  int? _sessionId;
  int? _termId;
  String? _levelName;
  num? _levelAmount;
  bool _loading = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _maps(dynamic l) => ((l as List?) ?? const [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = <String, dynamic>{};
      if (_sessionId != null) q['session_id'] = _sessionId;
      if (_termId != null) q['term_id'] = _termId;
      final d = Map<String, dynamic>.from(
          await _ctrl.cachedGet('payslips', query: q.isEmpty ? null : q) as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _sessionId = (d['session_id'] as num?)?.toInt();
      _termId = (d['term_id'] as num?)?.toInt();
      _levelName = d['level_name'] as String?;
      _levelAmount = d['level_base_amount'] as num?;
      _payrolls = _maps(d['payrolls']);
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(children: [
        RkHeader('My payslips', subtitle: 'Pay history by term', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.receipt_long_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
        Expanded(child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (_sessions.isNotEmpty)
              PickField<int>(
                value: _sessions.any((s) => s['id'] == _sessionId) ? _sessionId : null,
                decoration: const InputDecoration(labelText: 'Session'),
                items: [
                  for (final s in _sessions)
                    DropdownMenuItem(value: s['id'] as int, child: Text('${s['name']}')),
                ],
                onChanged: (v) {
                  _sessionId = v;
                  _termId = null;
                  _load();
                },
              ),
            const SizedBox(height: 12),
            if (_terms.isNotEmpty)
              PickField<int>(
                value: _terms.any((t) => t['id'] == _termId) ? _termId : null,
                decoration: const InputDecoration(labelText: 'Term'),
                items: [
                  for (final t in _terms)
                    DropdownMenuItem(value: t['id'] as int, child: Text('${t['name']}')),
                ],
                onChanged: (v) {
                  _termId = v;
                  _load();
                },
              ),
            const SizedBox(height: 12),
            if (_levelName != null)
              RkCard(
                margin: EdgeInsets.zero,
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: AccentIcon(Icons.workspace_premium, color: accentAt(3), size: 40),
                  title: Text(_levelName!),
                  subtitle: Text(_levelAmount == null
                      ? 'Salary level'
                      : 'Salary level  |  ${_money(_levelAmount)}'),
                ),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              ErrorBox(_error!)
            else if (_payrolls.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 32),
                child: Center(child: Text('No payslip has been generated for this term yet.')),
              )
            else
              for (final p in _payrolls) _PayslipCard(p),
          ],
        ),
      )),
      ]),
    );
  }
}

class _PayslipCard extends StatelessWidget {
  final Map<String, dynamic> p;
  const _PayslipCard(this.p);

  @override
  Widget build(BuildContext context) {
    final status = (p['status'] ?? '').toString();
    final paid = status == 'paid';
    final c = paid ? Colors.green.shade600 : Colors.orange.shade700;
    final deds = ((p['deductions'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return RkCard(
      margin: const EdgeInsets.only(top: 12),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('Month ${p['month']}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(status.isEmpty ? '' : status[0].toUpperCase() + status.substring(1),
                  style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
            PdfButton(path: 'payroll/payslip/pdf', query: () => {'id': p['id']}, dialogTitle: 'Save pay slip'),
          ]),
          const SizedBox(height: 2),
          Text('${_niceDate(p['start_date'])}  to  ${_niceDate(p['end_date'])}',
              style: Theme.of(context).textTheme.bodySmall),
          const Divider(height: 20),
          _row(context, 'Base salary', _money(p['base_salary'] as num?)),
          _row(context, 'Total deductions', '-${_money(p['total_deductions'] as num?)}',
              color: Colors.red.shade600),
          const SizedBox(height: 4),
          _row(context, 'Net pay', _money(p['net_salary'] as num?), bold: true, color: Theme.of(context).colorScheme.primary),
          if (paid && p['paid_at'] != null) ...[
            const SizedBox(height: 4),
            Text('Paid on ${_niceDate(p['paid_at'])}', style: Theme.of(context).textTheme.bodySmall),
          ],
          if (deds.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final d in deds) _DeductionTile(d),
          ],
        ]),
      ),
    );
  }

  Widget _row(BuildContext context, String l, String v, {bool bold = false, Color? color}) {
    final st = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: bold ? FontWeight.w700 : null,
          color: color,
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [Expanded(child: Text(l, style: st)), Text(v, style: st)]),
    );
  }
}

class _DeductionTile extends StatelessWidget {
  final Map<String, dynamic> d;
  const _DeductionTile(this.d);

  @override
  Widget build(BuildContext context) {
    final events = ((d['events'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text('${d['label']}'),
      subtitle: Text('${d['count']} instance(s)'),
      trailing: Text('-${_money(d['amount'] as num?)}',
          style: TextStyle(color: Colors.red.shade600, fontWeight: FontWeight.w700)),
      children: [
        if (events.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Align(alignment: Alignment.centerLeft, child: Text('No details recorded.')),
          )
        else
          for (final e in events)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text([
                _niceDate(e['date']),
                if (e['time'] != null) '${e['time']}',
              ].join('  ')),
              subtitle: (e['description'] ?? '').toString().isEmpty
                  ? null
                  : Text('${e['description']}'),
              trailing: e['amount'] == null ? null : Text(_money(e['amount'] as num?)),
            ),
      ],
    );
  }
}
