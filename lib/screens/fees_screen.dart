import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'receipt_screen.dart';
import 'widgets.dart';

String naira(num v) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(2);
  final parts = s.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  final dec = parts[1] == '00' ? '' : '.${parts[1]}';
  return '${neg ? '-' : ''}\u20A6$whole$dec';
}

Color statusColor(BuildContext c, String s) {
  switch (s) {
    case 'paid':
      return Colors.green.shade600;
    case 'scholarship':
      return Colors.blue.shade600;
    default:
      return Colors.red.shade600;
  }
}

String statusLabel(Map<String, dynamic> s) {
  switch (s['status']) {
    case 'paid':
      return 'Paid';
    case 'scholarship':
      return 'Scholarship';
    default:
      return ((s['paid'] as num?) ?? 0) > 0 ? 'Part paid' : 'Unpaid';
  }
}

class FeesScreen extends ConsumerStatefulWidget {
  const FeesScreen({super.key});

  @override
  ConsumerState<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends ConsumerState<FeesScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _classes = [];
  int? _sessionId, _termId, _classId;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _students = [];
  String _query = '';
  bool _loading = true;
  bool _loadingRoster = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _init();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  List<Map<String, dynamic>> get _termsOfSession =>
      _terms.where((t) => t['session_id'] == _sessionId).toList();

  Future<void> _init() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('fees/options') as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _classes = _maps(d['classes']);
      _sessionId = (d['current_session_id'] as num?)?.toInt() ??
          (_sessions.isNotEmpty ? _sessions.first['id'] as int : null);
      final ts = _termsOfSession;
      _termId = (d['current_term_id'] as num?)?.toInt();
      if (!ts.any((t) => t['id'] == _termId)) _termId = ts.isNotEmpty ? ts.first['id'] as int : null;
      if (_classes.isNotEmpty) _classId = _classes.first['id'] as int;
      if (mounted) setState(() => _loading = false);
      await _loadRoster();
    } on ApiException catch (e) {
      if (mounted) setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  Future<void> _loadRoster() async {
    if (_sessionId == null || _termId == null || _classId == null) return;
    setState(() {
      _loadingRoster = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('fees/roster', query: {
        'session_id': _sessionId,
        'term_id': _termId,
        'class_id': _classId,
      }) as Map);
      _summary = Map<String, dynamic>.from(d['summary'] as Map);
      _students = _maps(d['students']);
    } on ApiException catch (e) {
      _error = e.message;
      _students = [];
      _summary = {};
    }
    if (mounted) setState(() => _loadingRoster = false);
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _openStudent(Map<String, dynamic> s) async {
    final done = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PaySheet(
        student: s,
        sessionId: _sessionId!,
        termId: _termId!,
        classId: _classId!,
      ),
    );
    if (done != null) {
      _snack(done);
      await _loadRoster();
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _students
        .where((s) => _query.isEmpty || s['name'].toString().toLowerCase().contains(_query.toLowerCase()))
        .toList();
    return Scaffold(
      body: Column(children: [
        CurvedHeader(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 30),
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
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Collect fees', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    Text('Record and track students\' payments', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                  ]),
                ),
                Tooltip(
                  message: 'Debtors',
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: (_sessionId == null || _termId == null)
                          ? null
                          : () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => DebtorsScreen(
                                  sessionId: _sessionId!, termId: _termId!, classes: _classes, classId: _classId))),
                      child: const SizedBox(width: 44, height: 44, child: Icon(Icons.warning_amber_rounded, color: Colors.white)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(children: [
                  Row(children: [
                    Expanded(
                      child: PickField<int>(
                        value: _sessionId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Session', prefixIcon: Icon(Icons.event_note_outlined)),
                        items: [
                          for (final s in _sessions)
                            DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString())),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _sessionId = v;
                            final ts = _termsOfSession;
                            _termId = ts.isNotEmpty ? ts.first['id'] as int : null;
                          });
                          _loadRoster();
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PickField<int>(
                        value: _termId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Term', prefixIcon: Icon(Icons.layers_outlined)),
                        items: [
                          for (final t in _termsOfSession)
                            DropdownMenuItem(value: t['id'] as int, child: Text(t['name'].toString())),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _termId = v);
                          _loadRoster();
                        },
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  PickField<int>(
                    value: _classId,
                    decoration: const InputDecoration(labelText: 'Class', prefixIcon: Icon(Icons.groups_outlined)),
                    items: [
                      for (final c in _classes)
                        DropdownMenuItem(value: c['id'] as int, child: Text(c['name'].toString())),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _classId = v);
                      _loadRoster();
                    },
                  ),
                ]),
              ),
              if (_error != null) Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)),
              if (_summary.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: brandGradient(Theme.of(context).colorScheme),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [BoxShadow(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 8))],
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: _stat('Expected', naira(_summary['expected'] as num), Icons.payments_outlined)),
                        Expanded(child: _stat('Collected', naira(_summary['paid'] as num), Icons.south_west)),
                        Expanded(child: _stat('Balance', naira(_summary['balance'] as num), Icons.balance)),
                      ]),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          minHeight: 9,
                          color: const Color(0xFFFFC83D),
                          backgroundColor: Colors.white.withValues(alpha: 0.25),
                          value: ((_summary['expected'] as num) > 0)
                              ? ((_summary['paid'] as num) / (_summary['expected'] as num)).clamp(0.0, 1.0).toDouble()
                              : 0.0,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                          '${_summary['paid_count']} paid, ${_summary['unpaid_count']} not fully paid'
                          '${(_summary['scholarship_count'] ?? 0) > 0 ? ', ${_summary['scholarship_count']} scholarship' : ''}',
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search student...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    filled: true,
                    fillColor: Theme.of(context).cardTheme.color,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5)),
                  ),
                ),
              ),
              Expanded(
                child: _loadingRoster
                    ? const Center(child: CircularProgressIndicator())
                    : shown.isEmpty
                        ? const Center(child: Text('No students found.'))
                        : RefreshIndicator(
                            onRefresh: _loadRoster,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                              itemCount: shown.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (_, i) {
                                final s = shown[i];
                                final c = statusColor(context, s['status'].toString());
                                return Card(
                                  margin: EdgeInsets.zero,
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () => _openStudent(s),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(children: [
                                        PersonAvatar(name: s['name'].toString(), radius: 23, studentId: int.tryParse('${s['id']}')),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                            Text(s['name'].toString(),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5)),
                                            const SizedBox(height: 4),
                                            Text(
                                              s['status'] == 'scholarship'
                                                  ? 'Scholarship'
                                                  : 'Paid ${naira(s['paid'] as num)} of ${naira(s['expected'] as num)}',
                                              style: Theme.of(context).textTheme.bodySmall,
                                            ),
                                          ]),
                                        ),
                                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                          Text(naira(s['expected'] as num), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                                          const SizedBox(height: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: c.withValues(alpha: 0.14),
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            child: Text(statusLabel(s),
                                                style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w800)),
                                          ),
                                        ]),
                                        const SizedBox(width: 6),
                                        const ChevronPill(),
                                      ]),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ])),
      ]),
    );
  }

  Widget _stat(String label, String value, IconData icon) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 15, color: Colors.white70),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
        const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17))),
      ]);
}

/// Bottom sheet for one student: breakdown, add a payment, view history.
class _PaySheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> student;
  final int sessionId, termId, classId;
  const _PaySheet({required this.student, required this.sessionId, required this.termId, required this.classId});

  @override
  ConsumerState<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends ConsumerState<_PaySheet> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>>? _logs;
  bool _loadingLogs = false;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    final balance = (widget.student['balance'] as num).toDouble();
    final amt = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (amt == null || amt <= 0) {
      setState(() => _error = 'Enter an amount above zero.');
      return;
    }
    if (amt > balance + 0.001) {
      setState(() => _error = 'That is more than the balance of ${naira(balance)}.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Record payment?'),
        content: Text('Add ${naira(amt)} cash for ${widget.student['name']}. This is saved to the school records and the audit log.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Record'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'fees/pay', body: {
        'student_id': widget.student['id'],
        'class_id': widget.classId,
        'session_id': widget.sessionId,
        'term_id': widget.termId,
        'amount': amt,
        'reason': _reason.text.trim(),
      }) as Map);
      if (!mounted) return;
      Navigator.pop(context, 'Recorded ${naira(amt)}. Receipt no. ${d['receipt_number']}. Balance ${naira(d['balance'] as num)}.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Fix the total already recorded for the term (website: update payment). Needs a reason and goes to the audit log.
  Future<void> _correct() async {
    final paid = (widget.student['paid'] as num).toDouble();
    final amt = TextEditingController(text: paid.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), ''));
    final why = TextEditingController();
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Correct payment'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Recorded now: ${naira(paid)}. Type the correct total paid for this term.'),
              const SizedBox(height: 12),
              TextField(
                controller: amt,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: const InputDecoration(labelText: 'Correct total paid', prefixText: '\u20A6 '),
              ),
              const SizedBox(height: 12),
              TextField(controller: why, decoration: const InputDecoration(labelText: 'Reason for the correction *')),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: TextStyle(color: Colors.red.shade600))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () {
                final v = double.tryParse(amt.text.trim().replaceAll(',', ''));
                if (v == null || v < 0) {
                  setD(() => err = 'Enter the correct total (zero or more).');
                } else if (why.text.trim().isEmpty) {
                  setD(() => err = 'Write the reason for the correction.');
                } else {
                  Navigator.pop(c, true);
                }
              },
              child: const Text('Save correction'),
            ),
          ],
        ),
      ),
    );
    final newAmt = double.tryParse(amt.text.trim().replaceAll(',', ''));
    final reason = why.text.trim();
    amt.dispose();
    why.dispose();
    if (ok != true || newAmt == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'fees/correct', body: {
        'student_id': widget.student['id'],
        'class_id': widget.classId,
        'session_id': widget.sessionId,
        'term_id': widget.termId,
        'new_amount': newAmt,
        'reason': reason,
      }) as Map);
      if (!mounted) return;
      Navigator.pop(context, 'Payment corrected to ${naira(newAmt)}. Balance ${naira(d['balance'] as num)}.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _history() async {
    setState(() => _loadingLogs = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).cachedGet('fees/audit',
          query: {'student_id': widget.student['id'], 'term_id': widget.termId}) as Map);
      _logs = ((d['logs'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loadingLogs = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.student;
    final items = Map<String, dynamic>.from((s['items'] as Map?) ?? const {});
    final balance = (s['balance'] as num).toDouble();
    final scholar = s['status'] == 'scholarship';
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            PersonAvatar(name: s['name'].toString(), radius: 24, studentId: int.tryParse('${s['id']}')),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s['name'].toString(),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                if ((s['reg_number'] ?? '').toString().isNotEmpty) Text(s['reg_number'].toString()),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          for (final e in items.entries)
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                Icon(Icons.school_outlined, size: 20, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700))),
                Text(naira(e.value as num), style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
            ),
          const Divider(height: 20),
          Row(children: [const Expanded(child: Text('Expected')), Text(naira(s['expected'] as num))]),
          Row(children: [const Expanded(child: Text('Paid')), Text(naira(s['paid'] as num))]),
          Row(children: [
            const Expanded(child: Text('Balance', style: TextStyle(fontWeight: FontWeight.w700))),
            Text(naira(balance),
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: balance > 0 ? Colors.red.shade600 : Colors.green.shade600)),
          ]),
          if ((s['receipt_number']) != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ReceiptScreen(number: (s['receipt_number'] as num).toInt()))),
                icon: const Icon(Icons.receipt_long),
                label: Text('View receipt no. ${s['receipt_number']}'),
              ),
            ),
          const SizedBox(height: 16),
          if (scholar)
            const Text('This student is on a scholarship. No payment is needed.')
          else if (balance <= 0)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(Icons.check_circle, color: Colors.green.shade600),
                const SizedBox(width: 10),
                const Expanded(child: Text('Fully paid. Nothing more to collect.', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            )
          else ...[
            TextField(
              controller: _amount,
              enabled: !_busy,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              decoration: InputDecoration(
                labelText: 'Amount received',
                prefixText: '\u20A6 ',
                suffixIcon: TextButton(
                  onPressed: _busy ? null : () => _amount.text = balance.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), ''),
                  child: const Text('Full balance'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            if (_error != null) ...[const SizedBox(height: 12), ErrorBox(_error!)],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _pay,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.check_circle_outline, size: 22),
                      SizedBox(width: 8),
                      Text('Record payment'),
                    ]),
            ),
          ],
          if (!scholar && (s['paid'] as num) > 0) ...[
            if (_error != null && balance <= 0) ...[const SizedBox(height: 8), ErrorBox(_error!)],
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _busy ? null : _correct,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Correct payment'),
            ),
          ],
          const SizedBox(height: 8),
          if (_logs == null)
            TextButton(
              onPressed: _loadingLogs ? null : _history,
              child: _loadingLogs ? const Text('Loading') : const Text('Payment history'),
            )
          else if (_logs!.isEmpty)
            const Padding(padding: EdgeInsets.all(8), child: Text('No history for this term yet.'))
          else
            for (final l in _logs!)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  dense: true,
                  title: Text('${naira(l['old_amount'] as num)} to ${naira(l['new_amount'] as num)}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${l['by']} (${l['role']}), ${l['at']}'
                      '${(l['reason'] ?? '').toString().isNotEmpty ? '\n${l['reason']}' : ''}'),
                ),
              ),
        ]),
      ),
    );
  }
}

class DebtorsScreen extends ConsumerStatefulWidget {
  final int sessionId, termId;
  final List<Map<String, dynamic>> classes;
  final int? classId;
  const DebtorsScreen({super.key, required this.sessionId, required this.termId, required this.classes, this.classId});

  @override
  ConsumerState<DebtorsScreen> createState() => _DebtorsScreenState();
}

class _DebtorsScreenState extends ConsumerState<DebtorsScreen> {
  int? _classId; // null = whole school
  bool _left = false; // false = students still in school, true = students who left
  List<Map<String, dynamic>> _rows = [];
  num _total = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _classId = widget.classId;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).cachedGet('fees/debtors', query: {
        'session_id': widget.sessionId,
        'term_id': widget.termId,
        if (_classId != null) 'class_id': _classId,
        if (_left) 'left': 1,
      }) as Map);
      _total = d['total_owed'] as num;
      _rows = ((d['debtors'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on ApiException catch (e) {
      _error = e.message;
      _rows = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Debt recovery for a student who has left (website: Debtors page, Recover).
  Future<void> _recover(Map<String, dynamic> r) async {
    final balance = (r['balance'] as num).toDouble();
    final amt = TextEditingController(text: balance.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), ''));
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Recover debt'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${r['name']} owes ${naira(balance)}. How much was paid today?'),
              const SizedBox(height: 12),
              TextField(
                controller: amt,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: const InputDecoration(labelText: 'Amount paid today', prefixText: '\u20A6 '),
              ),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: TextStyle(color: Colors.red.shade600))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () {
                final v = double.tryParse(amt.text.trim().replaceAll(',', ''));
                if (v == null || v <= 0) {
                  setD(() => err = 'Enter an amount above zero.');
                } else if (v > balance + 0.005) {
                  setD(() => err = 'That is more than the balance.');
                } else {
                  Navigator.pop(c, true);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final v = double.tryParse(amt.text.trim().replaceAll(',', ''));
    amt.dispose();
    if (ok != true || v == null) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'fees/recover', body: {
        'student_id': r['id'],
        'class_id': r['class_id'],
        'session_id': widget.sessionId,
        'term_id': widget.termId,
        'amount': v,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Recovered ${naira(v)} from ${r['name']}.')));
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    const red = Color(0xFFD64545);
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
                const Expanded(
                  child: Text('Debtors',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Current students')),
                  ButtonSegment(value: true, label: Text('Left students')),
                ],
                selected: {_left},
                onSelectionChanged: (v) {
                  setState(() => _left = v.first);
                  _load();
                },
              ),
              const SizedBox(height: 14),
              PickCard<int?>(
                label: 'Class',
                icon: Icons.school_outlined,
                value: _classId,
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Whole school')),
                  for (final c in widget.classes) DropdownMenuItem<int?>(value: c['id'] as int, child: Text(c['name'].toString())),
                ],
                onChanged: (v) {
                  setState(() => _classId = v);
                  _load();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _error == null) ...[
                Container(
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: red.withValues(alpha: 0.25)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(19),
                    child: IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Container(width: 5, color: Colors.orange.shade600),
                        Expanded(
                          child: Container(
                            color: red.withValues(alpha: 0.08),
                            padding: const EdgeInsets.all(14),
                            child: Row(children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(color: red.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                                child: const Icon(Icons.warning_amber_rounded, color: red, size: 28),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text('${_rows.length} ${_left ? 'left ' : ''}student${_rows.length == 1 ? '' : 's'} owing',
                                    style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(color: red.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
                                child: Text(naira(_total), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: red)),
                              ),
                            ]),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (_rows.isEmpty)
                  Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(_left ? 'No left student owes for this term.' : 'Nobody owes for this term.'))),
                for (final r in _rows)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                    ),
                    child: Row(children: [
                      PersonAvatar(name: r['name'].toString(), radius: 24, studentId: int.tryParse('${r['id']}')),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r['name'].toString(), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          Text('${r['class_name']}', style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                          if ('${r['parent_phone'] ?? ''}'.isNotEmpty || '${r['parent_name'] ?? ''}'.isNotEmpty)
                            Text(
                              [if ('${r['parent_name'] ?? ''}'.isNotEmpty) '${r['parent_name']}', if ('${r['parent_phone'] ?? ''}'.isNotEmpty) '${r['parent_phone']}'].join(' · '),
                              style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          const SizedBox(height: 2),
                          Row(children: [
                            Icon(Icons.payments_outlined, size: 16, color: Colors.orange.shade700),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text('Paid ${naira(r['paid'] as num)} of ${naira(r['expected'] as num)}',
                                  style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                            ),
                          ]),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: red.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
                        child: Text(naira(r['balance'] as num), style: const TextStyle(color: red, fontWeight: FontWeight.w800, fontSize: 15)),
                      ),
                      if (_left)
                        IconButton(
                          tooltip: 'Recover debt',
                          onPressed: () => _recover(r),
                          icon: const Icon(Icons.payments_outlined),
                        ),
                    ]),
                  ),
              ],
            ],
          ),
        ),
      ]),
    );
  }
}
