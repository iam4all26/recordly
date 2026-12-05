import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'expenses_screen.dart' show ymd;
import 'fees_screen.dart' show naira;
import 'receipt_screen.dart';
import 'widgets.dart';

class FeeReportScreen extends ConsumerStatefulWidget {
  const FeeReportScreen({super.key});

  @override
  ConsumerState<FeeReportScreen> createState() => _FeeReportScreenState();
}

class _FeeReportScreenState extends ConsumerState<FeeReportScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [];
  int? _sessionId, _termId;
  DateTime _date = DateTime.now();
  Map<String, dynamic>? _r;
  bool _loading = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _init();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  List<Map<String, dynamic>> get _termsOfSession => _terms.where((t) => t['session_id'] == _sessionId).toList();

  Future<void> _init() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'fees/options') as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _sessionId = (d['current_session_id'] as num?)?.toInt() ?? (_sessions.isNotEmpty ? _sessions.first['id'] as int : null);
      _termId = (d['current_term_id'] as num?)?.toInt();
      final ts = _termsOfSession;
      if (!ts.any((t) => t['id'] == _termId)) _termId = ts.isNotEmpty ? ts.first['id'] as int : null;
    } on ApiException catch (e) {
      _error = e.message;
      if (mounted) setState(() => _loading = false);
      return;
    }
    await _load();
  }

  Future<void> _load() async {
    if (_sessionId == null || _termId == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _r = Map<String, dynamic>.from(await _ctrl.authed('GET', 'fees/report',
          query: {'session_id': _sessionId, 'term_id': _termId, 'date': ymd(_date)}) as Map);
    } on ApiException catch (e) {
      _error = e.message;
      _r = null;
    }
    if (mounted) setState(() => _loading = false);
  }

  Widget _tile(String label, num v, {bool bold = false}) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            Text(naira(v),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: bold ? Theme.of(context).colorScheme.primary : null)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppBar(title: const Text('Fee report'), actions: [
        PdfButton(
          path: 'fees/report/pdf',
          dialogTitle: 'Save fee report',
          enabled: _r != null,
          query: () => {'session_id': _sessionId, 'term_id': _termId, 'date': ymd(_date)},
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(
            child: PickField<int>(
              value: _sessionId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Session'),
              items: [for (final s in _sessions) DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _sessionId = v;
                  final ts = _termsOfSession;
                  _termId = ts.isNotEmpty ? ts.first['id'] as int : null;
                });
                _load();
              },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: PickField<int>(
              value: _termsOfSession.any((t) => t['id'] == _termId) ? _termId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Term'),
              items: [for (final t in _termsOfSession) DropdownMenuItem(value: t['id'] as int, child: Text(t['name'].toString()))],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _termId = v);
                _load();
              },
            ),
          ),
        ]),
        const SizedBox(height: 16),
        if (_error != null) ErrorBox(_error!),
        if (_loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
        if (!_loading && r != null) ...[
          Row(children: [
            Expanded(child: _tile('Collected', r['total_collected'] as num, bold: true)),
            const SizedBox(width: 8),
            Expanded(child: _tile('Expenses', r['expenses'] as num)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _tile('Tuition', r['tuition'] as num)),
            const SizedBox(width: 8),
            Expanded(child: _tile('Levies and extras', r['levies_and_extras'] as num)),
          ]),
          const SizedBox(height: 8),
          _tile('Net (collected minus expenses)', r['net'] as num, bold: true),
          const SizedBox(height: 20),
          Text('By month', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if ((r['months'] as List).isEmpty) const Text('No payments yet for this term.'),
          for (final m in (r['months'] as List))
            Card(
              child: ListTile(
                leading: AccentIcon(Icons.calendar_month, color: accentAt(0), size: 38),
                title: Text(m['label'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${m['count']} payment${m['count'] == 1 ? '' : 's'}'),
                trailing: Text(naira(m['total'] as num), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: Text('Payments on a day', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
            TextButton.icon(
              onPressed: () async {
                final p = await showDatePicker(
                    context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now());
                if (p != null) {
                  setState(() => _date = p);
                  _load();
                }
              },
              icon: const Icon(Icons.event),
              label: Text(ymd(_date)),
            ),
          ]),
          Card(
            child: ListTile(
              title: const Text('Total for the day'),
              trailing: Text(naira(r['day_total'] as num), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 8),
          if ((r['day'] as List).isEmpty) const Text('No payments on this day.'),
          for (final p in (r['day'] as List))
            Card(
              child: ListTile(
                leading: PersonAvatar(name: p['student'].toString(), radius: 20),
                title: Text(p['student'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${p['class_name'] ?? ''}${(p['by'] ?? '').toString().isNotEmpty ? '  |  ${p['by']}' : ''}'),
                trailing: Text(naira(p['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: p['receipt_number'] == null
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ReceiptScreen(number: (p['receipt_number'] as num).toInt()))),
              ),
            ),
        ],
      ]),
    );
  }
}
