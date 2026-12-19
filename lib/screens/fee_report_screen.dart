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

  int _tab = 0;

  static const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String _dm(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';

  /// Same choices as the website's fee report PDF: the period (day, week, month or whole term) and who collected.
  Future<Map<String, dynamic>?> _askReport(BuildContext context) {
    final actors = _maps(_r?['actors']);
    var scope = 'termly';
    String actor = 'all';
    final weekEnd = _date.add(const Duration(days: 6));
    final ym = '${_date.year}-${_date.month.toString().padLeft(2, '0')}';
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Fee report PDF', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Choose what the report should cover.', style: TextStyle(color: Theme.of(c).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 12),
              for (final o in [
                ['termly', 'Whole term', 'Every payment in the selected term'],
                ['daily', 'One day', _dm(_date)],
                ['weekly', 'One week', '${_dm(_date)} to ${_dm(weekEnd)}'],
                ['monthly', 'One month', '${_mon[_date.month - 1]} ${_date.year}'],
              ])
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: o[0],
                  groupValue: scope,
                  onChanged: (v) => setS(() => scope = v ?? scope),
                  title: Text(o[1], style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(o[2]),
                ),
              const SizedBox(height: 6),
              PickField<String>(
                value: actor,
                decoration: const InputDecoration(labelText: 'Collected by'),
                items: [
                  const DropdownMenuItem(value: 'all', child: Text('All staff')),
                  for (final a in actors) DropdownMenuItem(value: '${a['id']}', child: Text('${a['name']}')),
                ],
                onChanged: (v) => setS(() => actor = v ?? 'all'),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => Navigator.pop(c, {
                  'scope': scope,
                  'actor_id': actor,
                  if (scope == 'daily') 'date': ymd(_date),
                  if (scope == 'weekly') 'week': ymd(_date),
                  if (scope == 'monthly') 'month': ym,
                }),
                child: const Text('Create PDF'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _hdr(BuildContext context, String title, {Widget? trailing}) => CurvedHeader(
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
              Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
              if (trailing != null) trailing,
            ]),
          ),
        ),
      );

  Widget _tile(IconData icon, Color c, String label, num v) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: c.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: c, size: 21),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(naira(v), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              ]),
            ),
          ]),
        ),
      );

  BoxDecoration _card(ColorScheme cs) => BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      );

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _hdr(
          context,
          'Fee Report',
          trailing: Container(
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
            child: PdfButton(color: Colors.white, 
              path: 'fees/report/pdf',
              dialogTitle: 'Save fee report',
              enabled: _r != null,
              query: () => {'session_id': _sessionId, 'term_id': _termId, 'date': ymd(_date)},
              ask: _askReport,
            ),
          ),
        ),
        Expanded(
          child: SwipeTabs(index: _tab, count: 2, onChanged: (i) => setState(() => _tab = i), child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: PickCard<int>(
                  value: _sessionId,
                  label: 'Session',
                  icon: Icons.calendar_month_outlined,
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
              const SizedBox(width: 10),
              Expanded(
                child: PickCard<int>(
                  value: _termsOfSession.any((t) => t['id'] == _termId) ? _termId : null,
                  label: 'Term',
                  icon: Icons.layers_outlined,
                  items: [for (final t in _termsOfSession) DropdownMenuItem(value: t['id'] as int, child: Text(t['name'].toString()))],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _termId = v);
                    _load();
                  },
                ),
              ),
            ]),
            const SizedBox(height: 14),
            if (_error != null) ErrorBox(_error!),
            if (_loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            if (!_loading && r != null) ...[
              Row(children: [
                _tile(Icons.savings_outlined, const Color(0xFF1E9E5A), 'Collected', r['total_collected'] as num),
                const SizedBox(width: 10),
                _tile(Icons.receipt_long_outlined, const Color(0xFFE5484D), 'Expenses', r['expenses'] as num),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _tile(Icons.school_outlined, const Color(0xFF2F6FED), 'Tuition', r['tuition'] as num),
                const SizedBox(width: 10),
                _tile(Icons.layers_outlined, const Color(0xFFE08A00), 'Levies & extras', r['levies_and_extras'] as num),
              ]),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(13)),
                    child: Icon(Icons.bar_chart_rounded, color: cs.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Net (Collected - Expenses)', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      Text(naira(r['net'] as num), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: cs.primary)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              Row(children: [
                for (var i = 0; i < 2; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _tab = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2.5, color: _tab == i ? cs.primary : cs.outlineVariant.withValues(alpha: 0.5)))),
                        alignment: Alignment.center,
                        child: Text(i == 0 ? 'By month' : 'Payments on a day',
                            style: TextStyle(fontWeight: FontWeight.w800, color: _tab == i ? cs.primary : cs.onSurfaceVariant)),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 12),
              if (_tab == 0) ...[
                if ((r['months'] as List).isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text('No payments yet for this term.', style: TextStyle(color: cs.onSurfaceVariant))),
                for (final m in (r['months'] as List))
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: _card(cs),
                    child: Row(children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                        child: Icon(Icons.calendar_month_outlined, color: cs.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(m['label'].toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          Text('${m['count']} payment${m['count'] == 1 ? '' : 's'}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                        ]),
                      ),
                      Text(naira(m['total'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                  ),
              ] else ...[
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    final p = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now());
                    if (p != null) {
                      setState(() => _date = p);
                      _load();
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: _card(cs),
                    child: Row(children: [
                      Icon(Icons.event, color: cs.primary),
                      const SizedBox(width: 10),
                      Expanded(child: Text(ymd(_date), style: const TextStyle(fontWeight: FontWeight.w800))),
                      Text('Total ${naira(r['day_total'] as num)}', style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),
                if ((r['day'] as List).isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text('No payments on this day.', style: TextStyle(color: cs.onSurfaceVariant))),
                for (final p in (r['day'] as List))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: p['receipt_number'] == null
                          ? null
                          : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(number: (p['receipt_number'] as num).toInt()))),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: _card(cs),
                        child: Row(children: [
                          PersonAvatar(name: p['student'].toString(), radius: 21, studentId: int.tryParse('${p['student_id']}')),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(p['student'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('${p['class_name'] ?? ''}${(p['by'] ?? '').toString().isNotEmpty ? '  |  ${p['by']}' : ''}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                            ]),
                          ),
                          Text(naira(p['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                          if (p['receipt_number'] != null) Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                        ]),
                      ),
                    ),
                  ),
              ],
            ],
          ])),
        ),
      ]),
    );
  }
}
