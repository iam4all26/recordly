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

  Widget sessionField(VoidCallback onChange) => PickField<int?>(
        value: sessionId,
        decoration: const InputDecoration(labelText: 'Session'),
        items: sessions.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
        onChanged: (v) {
          sessionId = v;
          final ts = termsOfSession;
          termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
          onChange();
        },
      );

  Widget termField(VoidCallback onChange) => PickField<int?>(
        value: termId,
        decoration: const InputDecoration(labelText: 'Term'),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Staff misconduct')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_error != null) ErrorBox(_error!),
          if (_scope.sessions.isNotEmpty) ...[
            _scope.sessionField(() { setState(() {}); _load(); }),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Record misconduct', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  PickField<int?>(
                    value: _staffId,
                    decoration: const InputDecoration(labelText: 'Staff member'),
                    items: _staff.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
                    onChanged: (v) => setState(() => _staffId = v),
                  ),
                  const SizedBox(height: 12),
                  _scope.termField(() => setState(() {})),
                  const SizedBox(height: 12),
                  _DateField(label: 'Date', value: _date, onChanged: (d) => setState(() => _date = d)),
                  const SizedBox(height: 12),
                  TextField(controller: _desc, maxLines: 3, decoration: const InputDecoration(labelText: 'What happened')),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _add, child: const Text('Add record'))),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Text('Records this session', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
          ],
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _records.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(16), child: Text('No misconduct records yet.')),
          for (final r in _records)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${r['staff']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                      Text('${r['status']}'.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _color('${r['status']}'))),
                    ]),
                    Text('${r['date']} · ${r['term']}', style: t.bodySmall),
                    const SizedBox(height: 6),
                    Text('${r['description']}'),
                    if (r['status'] == 'pending') ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        FilledButton(onPressed: _busy ? null : () => _review(r, 'approve'), child: const Text('Approve')),
                        OutlinedButton(onPressed: _busy ? null : () => _review(r, 'reject'), child: const Text('Reject')),
                      ]),
                    ],
                  ]),
                ),
              ),
            ),
        ]),
      ),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Manual deductions')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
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
                  Text('Add a deduction', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  PickField<int?>(
                    value: _staffId,
                    decoration: const InputDecoration(labelText: 'Staff member'),
                    items: _staff.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
                    onChanged: (v) => setState(() => _staffId = v),
                  ),
                  const SizedBox(height: 12),
                  PickField<int>(
                    value: _month,
                    decoration: const InputDecoration(labelText: 'Payroll month'),
                    items: [1, 2, 3].map((m) => DropdownMenuItem<int>(value: m, child: Text('Month $m'))).toList(),
                    onChanged: (v) => setState(() => _month = v ?? 1),
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: _title, decoration: const InputDecoration(labelText: 'Reason (e.g. Damaged laptop)')),
                  const SizedBox(height: 12),
                  TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount (₦)')),
                  const SizedBox(height: 12),
                  _DateField(label: 'Date', value: _date, onChanged: (d) => setState(() => _date = d)),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _add, child: const Text('Add deduction'))),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Text('Deductions this term', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
          ],
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(16), child: Text('No manual deductions for this term.')),
          for (final r in _rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  title: Text('${r['staff']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${r['title']}\nMonth ${r['month']} · ${r['date']} · ${r['status']}'),
                  isThreeLine: true,
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(naira(r['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (r['status'] == 'pending')
                      InkWell(onTap: _busy ? null : () => _delete(r), child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.delete_outline, size: 20)))
                    else
                      InkWell(onTap: _busy ? null : () => _reset(r), child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.restart_alt, size: 20))),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
