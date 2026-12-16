import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Future<bool> _confirm(BuildContext context, String title, String body) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes, continue')),
      ],
    ),
  );
  return r == true;
}

String _ini(String n) {
  final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
  return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
}

Widget _payHeader(BuildContext context, String title, String subtitle, IconData icon) {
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
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: Colors.white),
          ),
        ]),
      ),
    ),
  );
}

Widget _payPill(String label, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c)),
    );

/// Session and term pickers shared by the three screens. The server sends the lists and the current ids.
class _Scope {
  List<Map<String, dynamic>> sessions = [], terms = [];
  int? sessionId, termId;

  List<Map<String, dynamic>> get termsOfSession => terms.where((t) => _i(t['session_id']) == sessionId).toList();

  void read(Map<String, dynamic> d, {bool first = false}) {
    sessions = _maps(d['sessions']);
    terms = _maps(d['terms']);
    if (first || sessionId == null) {
      sessionId = (d['current_session_id'] as num?)?.toInt() ?? (sessions.isNotEmpty ? _i(sessions.first['id']) : null);
      termId = (d['current_term_id'] as num?)?.toInt();
    }
    if (!termsOfSession.any((t) => _i(t['id']) == termId)) {
      final ts = termsOfSession;
      termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
    }
  }

  Map<String, dynamic> get query => {
        if (sessionId != null) 'session_id': sessionId,
        if (termId != null) 'term_id': termId,
      };

  Widget sessionField(VoidCallback onChange) => PickCard<int?>(
        value: sessionId,
        label: 'Session',
        icon: Icons.calendar_month_outlined,
        items: sessions.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
        onChanged: (v) {
          sessionId = v;
          final ts = termsOfSession;
          termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
          onChange();
        },
      );

  Widget termField(VoidCallback onChange) => PickCard<int?>(
        value: termId,
        label: 'Term',
        icon: Icons.layers_outlined,
        items: termsOfSession.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
        onChanged: (v) {
          termId = v;
          onChange();
        },
      );
}

class _DateField extends StatelessWidget {
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  const _DateField({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final d = await showDatePicker(context: context, initialDate: value, firstDate: DateTime(2015), lastDate: DateTime.now().add(const Duration(days: 366)));
          if (d != null) onChanged(d);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20)),
          child: Text(_iso(value)),
        ),
      );
}

// ───────────────────────── Staff salaries ─────────────────────────

class StaffSalariesScreen extends ConsumerStatefulWidget {
  /// [embedded] gives just the body (no app bar), for use inside a tab.
  final bool embedded;
  const StaffSalariesScreen({super.key, this.embedded = false});

  @override
  ConsumerState<StaffSalariesScreen> createState() => _StaffSalariesScreenState();
}

class _StaffSalariesScreenState extends ConsumerState<StaffSalariesScreen> {
  final _scope = _Scope();
  List<Map<String, dynamic>> _rows = [], _levels = [], _unassigned = [];
  final Set<int> _picked = {};
  int? _levelId;
  final Set<int> _periods = {1, 2, 3};
  bool _loading = true, _busy = false, _first = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'salaries', query: _scope.query) as Map);
      _scope.read(d, first: _first);
      _first = false;
      _rows = _maps(d['salaries']);
      _levels = _maps(d['levels']);
      _unassigned = _maps(d['unassigned_staff']);
      _picked.removeWhere((id) => !_unassigned.any((u) => _i(u['id']) == id));
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _post(String path, Map<String, dynamic> body, {bool reload = true}) async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      if (mounted) _say(context, '${r['message'] ?? 'Done.'}');
      if (reload) await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    if (_picked.isEmpty || _levelId == null || _periods.isEmpty || _scope.termId == null) {
      return _say(context, 'Select staff, a salary level and at least one month.');
    }
    final lv = _levels.firstWhere((l) => _i(l['id']) == _levelId);
    final ok = await _confirm(context, 'Assign salary', 'Give ${_picked.length} staff the "${lv['name']}" level (${naira(lv['amount'] as num)}) for ${_periods.length} month(s)? This also sets their salary level.');
    if (!ok) return;
    await _post('salaries/save', {
      'session_id': _scope.sessionId,
      'term_id': _scope.termId,
      'salary_level_id': _levelId,
      'staff_ids': _picked.toList(),
      'periods': _periods.toList()..sort(),
    });
  }

  Future<void> _sync() async {
    final ok = await _confirm(context, 'Sync current term', 'Set this term\'s salaries to each person\'s current salary level amount? Amounts that differ will be replaced.');
    if (ok) await _post('salaries/sync', {});
  }

  Future<void> _remove(Map<String, dynamic> r) async {
    final ok = await _confirm(context, 'Delete salary records', 'Delete ${r['name']}\'s salary records for this term? Payslips already made are not touched.');
    if (ok) await _post('salaries/delete', {'staff_id': r['staff_id'], 'term_id': _scope.termId});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (widget.embedded)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(onPressed: _busy ? null : _sync, icon: const Icon(Icons.sync), label: const Text('Sync current term')),
            ),
          if (_error != null) ErrorBox(_error!),
          if (_scope.sessions.isNotEmpty) ...[
            _scope.sessionField(() { setState(() {}); _load(); }),
            const SizedBox(height: 12),
            _scope.termField(() { setState(() {}); _load(); }),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Assign salaries', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  PickField<int?>(
                    value: _levelId,
                    decoration: const InputDecoration(labelText: 'Salary level'),
                    items: _levels.map((l) => DropdownMenuItem<int?>(value: _i(l['id']), child: Text('${l['name']} · ${naira(l['amount'] as num)}'))).toList(),
                    onChanged: (v) => setState(() => _levelId = v),
                  ),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, children: [
                    for (final m in [1, 2, 3])
                      FilterChip(label: Text('Month $m'), selected: _periods.contains(m), onSelected: (v) => setState(() => v ? _periods.add(m) : _periods.remove(m))),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: Text('Staff with no salary this term (${_picked.length}/${_unassigned.length})', style: t.bodySmall)),
                    TextButton(
                      onPressed: () => setState(() {
                        if (_picked.length == _unassigned.length) { _picked.clear(); } else { _picked..clear()..addAll(_unassigned.map((u) => _i(u['id']))); }
                      }),
                      child: Text(_picked.length == _unassigned.length && _unassigned.isNotEmpty ? 'Clear' : 'Select all'),
                    ),
                  ]),
                  if (_unassigned.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Every staff member already has a salary for this term.')),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView(shrinkWrap: true, children: [
                      for (final u in _unassigned)
                        CheckboxListTile(
                          dense: true,
                          value: _picked.contains(_i(u['id'])),
                          onChanged: (v) => setState(() => v == true ? _picked.add(_i(u['id'])) : _picked.remove(_i(u['id']))),
                          title: Text('${u['name']}'),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Save salaries'))),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Text('Salaries set for this term', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
          ],
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(16), child: Text('No salaries set for this term yet.')),
          for (final r in _rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  title: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${r['level']}\n' +
                      [for (var k = 0; k < 3; k++) 'M${k + 1}: ${(r['months'] as List)[k] == null ? '-' : naira((r['months'] as List)[k] as num)}'].join('   ')),
                  isThreeLine: true,
                  trailing: IconButton(onPressed: _busy ? null : () => _remove(r), icon: const Icon(Icons.delete_outline)),
                ),
              ),
            ),
        ]),
      );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Staff salaries'), actions: [
        IconButton(tooltip: 'Sync current term', onPressed: _busy ? null : _sync, icon: const Icon(Icons.sync)),
      ]),
      body: body,
    );
  }
}

// ───────────────────────── Staff misconduct ─────────────────────────

class StaffMisconductScreen extends ConsumerStatefulWidget {
  const StaffMisconductScreen({super.key});

  @override
  ConsumerState<StaffMisconductScreen> createState() => _StaffMisconductScreenState();
}

class _StaffMisconductScreenState extends ConsumerState<StaffMisconductScreen> {
  final _scope = _Scope();
  List<Map<String, dynamic>> _records = [], _staff = [];
  int? _staffId;
  DateTime _date = DateTime.now();
  final _desc = TextEditingController();
  bool _loading = true, _busy = false, _first = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'misconduct', query: {if (_scope.sessionId != null) 'session_id': _scope.sessionId}) as Map);
      _scope.read(d, first: _first);
      _first = false;
      _records = _maps(d['records']);
      _staff = _maps(d['staff']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      if (mounted) _say(context, '${r['message'] ?? 'Done.'}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _add() async {
    if (_staffId == null || _scope.termId == null || _desc.text.trim().isEmpty) return _say(context, 'All fields are required.');
    await _post('misconduct/add', {'staff_id': _staffId, 'term_id': _scope.termId, 'date': _iso(_date), 'description': _desc.text.trim()});
    _desc.clear();
  }

  Future<void> _review(Map<String, dynamic> r, String decision) async {
    final ok = await _confirm(context, decision == 'approve' ? 'Approve record' : 'Reject record',
        decision == 'approve' ? 'Approved misconduct reduces ${r['staff']}\'s pay when payroll runs. Continue?' : 'Reject this record for ${r['staff']}?');
    if (ok) await _post('misconduct/review', {'id': r['id'], 'decision': decision});
  }

  Color _color(String s) => s == 'approved' ? Colors.red.shade700 : (s == 'rejected' ? Colors.grey : Colors.orange.shade800);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _payHeader(context, 'Staff Misconduct', 'Record and track staff offences', Icons.gavel_outlined),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
              if (_error != null) ErrorBox(_error!),
              if (_scope.sessions.isNotEmpty) ...[
                _scope.sessionField(() { setState(() {}); _load(); }),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      ColorTile(Icons.edit_note_outlined, color: cs.primary, size: 34),
                      const SizedBox(width: 10),
                      Text('Record misconduct', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 12),
                    PickCard<int?>(
                      value: _staffId,
                      label: 'Staff member *',
                      icon: Icons.person_outline,
                      hint: 'Select staff',
                      items: _staff.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
                      onChanged: (v) => setState(() => _staffId = v),
                    ),
                    const SizedBox(height: 10),
                    _scope.termField(() => setState(() {})),
                    const SizedBox(height: 10),
                    _DateField(label: 'Date *', value: _date, onChanged: (d) => setState(() => _date = d)),
                    const SizedBox(height: 10),
                    TextField(controller: _desc, minLines: 3, maxLines: 5, decoration: const InputDecoration(labelText: 'What happened *', alignLabelWithHint: true)),
                    const SizedBox(height: 14),
                    FilledButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add), label: const Text('Add Record')),
                  ]),
                ),
                const SizedBox(height: 16),
                Text('${_records.length} record${_records.length == 1 ? '' : 's'} this session', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
              ],
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _records.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(16), child: Text('No misconduct records yet.')),
              for (final r in _records)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CircleAvatar(
                        radius: 21,
                        backgroundColor: cs.primary.withValues(alpha: 0.12),
                        child: Text(_ini('${r['staff']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 14)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${r['staff']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          Row(children: [
                            Icon(Icons.calendar_month_outlined, size: 13, color: cs.onSurfaceVariant),
                            const SizedBox(width: 4),
                            Expanded(child: Text('${r['date']}  ·  ${r['term']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall)),
                          ]),
                        ]),
                      ),
                      const SizedBox(width: 6),
                      _payPill('${r['status']}'.isEmpty ? '' : '${r['status']}'[0].toUpperCase() + '${r['status']}'.substring(1), _color('${r['status']}')),
                    ]),
                    const SizedBox(height: 8),
                    Text('${r['description']}', style: t.bodyMedium),
                    if (r['status'] == 'pending') ...[
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade600, side: BorderSide(color: Colors.red.shade600)),
                            onPressed: _busy ? null : () => _review(r, 'reject'),
                            icon: const Icon(Icons.close, size: 18),
                            label: const Text('Reject'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: FilledButton.icon(onPressed: _busy ? null : () => _review(r, 'approve'), icon: const Icon(Icons.check, size: 18), label: const Text('Approve'))),
                      ]),
                    ],
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── Manual deductions ─────────────────────────

class ManualDeductionsScreen extends ConsumerStatefulWidget {
  const ManualDeductionsScreen({super.key});

  @override
  ConsumerState<ManualDeductionsScreen> createState() => _ManualDeductionsScreenState();
}

class _ManualDeductionsScreenState extends ConsumerState<ManualDeductionsScreen> {
  final _scope = _Scope();
  List<Map<String, dynamic>> _rows = [], _staff = [];
  int? _staffId;
  int _month = 1;
  DateTime _date = DateTime.now();
  final _title = TextEditingController(), _amount = TextEditingController();
  bool _loading = true, _busy = false, _first = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'deductions', query: _scope.query) as Map);
      _scope.read(d, first: _first);
      _first = false;
      _rows = _maps(d['deductions']);
      _staff = _maps(d['staff']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      if (mounted) _say(context, '${r['message'] ?? 'Done.'}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _add() async {
    final amt = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (_staffId == null || _scope.termId == null || _title.text.trim().isEmpty || amt == null || amt <= 0) {
      return _say(context, 'All fields are required and the amount must be positive.');
    }
    final ok = await _confirm(context, 'Add deduction', 'Take ${naira(amt)} (${_title.text.trim()}) from this staff member in month $_month?');
    if (!ok) return;
    await _post('deductions/add', {
      'staff_id': _staffId,
      'term_id': _scope.termId,
      'month': _month,
      'title': _title.text.trim(),
      'deduction_date': _iso(_date),
      'amount': amt,
    });
    _title.clear();
    _amount.clear();
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    final ok = await _confirm(context, 'Delete deduction', 'Delete "${r['title']}" (${naira(r['amount'] as num)}) for ${r['staff']}?');
    if (ok) await _post('deductions/delete', {'id': r['id']});
  }

  Future<void> _reset(Map<String, dynamic> r) async {
    final ok = await _confirm(context, 'Reset to pending', 'This was already taken in payroll. Resetting makes the next payroll run take ${naira(r['amount'] as num)} from ${r['staff']} again. Continue?');
    if (ok) await _post('deductions/reset', {'id': r['id']});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _payHeader(context, 'Manual Deductions', 'Add one-off deductions to staff payroll', Icons.remove_circle_outline),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
              if (_error != null) ErrorBox(_error!),
              if (_scope.sessions.isNotEmpty) ...[
                Row(children: [
                  Expanded(child: _scope.sessionField(() { setState(() {}); _load(); })),
                  const SizedBox(width: 10),
                  Expanded(child: _scope.termField(() { setState(() {}); _load(); })),
                ]),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      ColorTile(Icons.add, color: cs.primary, size: 34),
                      const SizedBox(width: 10),
                      Text('Add a deduction', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 12),
                    PickCard<int?>(
                      value: _staffId,
                      label: 'Staff member *',
                      icon: Icons.person_outline,
                      hint: 'Select staff',
                      items: _staff.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
                      onChanged: (v) => setState(() => _staffId = v),
                    ),
                    const SizedBox(height: 10),
                    PickCard<int>(
                      value: _month,
                      label: 'Payroll month *',
                      icon: Icons.calendar_month_outlined,
                      items: [1, 2, 3].map((m) => DropdownMenuItem<int>(value: m, child: Text('Month $m'))).toList(),
                      onChanged: (v) => setState(() => _month = v ?? 1),
                    ),
                    const SizedBox(height: 10),
                    TextField(controller: _title, decoration: const InputDecoration(labelText: 'Reason (e.g. Damaged laptop)', prefixIcon: Icon(Icons.edit_note_outlined))),
                    const SizedBox(height: 10),
                    TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount (₦) *', prefixIcon: Icon(Icons.payments_outlined))),
                    const SizedBox(height: 10),
                    _DateField(label: 'Date', value: _date, onChanged: (d) => setState(() => _date = d)),
                    const SizedBox(height: 14),
                    FilledButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add), label: const Text('Add Deduction')),
                  ]),
                ),
                const SizedBox(height: 16),
                Text('${_rows.length} manual deduction${_rows.length == 1 ? '' : 's'} this term', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
              ],
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(16), child: Text('No manual deductions for this term.')),
              for (final r in _rows)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 21,
                      backgroundColor: cs.primary.withValues(alpha: 0.12),
                      child: Text(_ini('${r['staff']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 14)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['staff']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        Text('${r['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                        Text('${naira(r['amount'] as num)}  ·  Month ${r['month']}  ·  ${r['date']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
                      ]),
                    ),
                    const SizedBox(width: 6),
                    _payPill('${r['status']}'.isEmpty ? '' : '${r['status']}'[0].toUpperCase() + '${r['status']}'.substring(1), r['status'] == 'pending' ? Colors.orange.shade800 : Colors.green.shade700),
                    if (r['status'] == 'pending')
                      IconButton(tooltip: 'Delete', onPressed: _busy ? null : () => _delete(r), icon: Icon(Icons.delete_outline, color: Colors.red.shade600))
                    else
                      IconButton(tooltip: 'Reset to pending', onPressed: _busy ? null : () => _reset(r), icon: Icon(Icons.restart_alt, color: cs.primary)),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
