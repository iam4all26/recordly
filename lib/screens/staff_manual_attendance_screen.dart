import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Admin: mark or correct every staff member's attendance for one day (the website's batch manual attendance editor, one day at a time).
class StaffManualAttendanceScreen extends ConsumerStatefulWidget {
  const StaffManualAttendanceScreen({super.key});
  @override
  ConsumerState<StaffManualAttendanceScreen> createState() => _StaffManualAttendanceScreenState();
}

class _StaffManualAttendanceScreenState extends ConsumerState<StaffManualAttendanceScreen> {
  DateTime _date = DateTime.now();
  List<Map<String, dynamic>> _staff = [];
  final Set<int> _changed = {};
  bool _loading = true;
  bool _saving = false;
  bool _working = true;
  String? _holiday;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  static const _labels = {'': 'Not marked', 'present': 'Present', 'partial': 'Signed in only', 'absent': 'Absent', 'on_leave': 'On leave'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
      _changed.clear();
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'staff-attendance/manual', query: {'date': _iso(_date)}) as Map);
      _staff = ((d['staff'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _working = d['is_working_day'] == true;
      _holiday = d['holiday']?.toString();
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)));
    if (d != null) {
      _date = d;
      await _load();
    }
  }

  Future<void> _shift(int days) async {
    _date = _date.add(Duration(days: days));
    await _load();
  }

  Future<void> _pickTime(Map<String, dynamic> s, String key) async {
    final cur = (s[key] ?? '').toString();
    final parts = cur.split(':');
    final init = parts.length >= 2 ? TimeOfDay(hour: int.tryParse(parts[0]) ?? 8, minute: int.tryParse(parts[1]) ?? 0) : const TimeOfDay(hour: 8, minute: 0);
    final t = await showTimePicker(context: context, initialTime: init);
    if (t == null) return;
    setState(() {
      s[key] = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      _changed.add(s['id'] as int);
    });
  }

  Future<void> _save() async {
    final entries = <Map<String, dynamic>>[];
    for (final s in _staff) {
      if (!_changed.contains(s['id'])) continue;
      entries.add({'user_id': s['id'], 'status': s['status'], 'sign_in': s['sign_in'], 'sign_out': s['sign_out']});
    }
    if (entries.isEmpty) {
      _say('You have not changed anything.');
      return;
    }
    setState(() => _saving = true);
    try {
      await _ctrl.authed('POST', 'staff-attendance/manual', body: {'date': _iso(_date), 'entries': entries});
      _say('Attendance saved.');
      await _load(quiet: true);
    } on ApiException catch (e) {
      _say(e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Manual attendance')),
      bottomNavigationBar: _changed.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save),
                  label: Text('Save ${_changed.length} change${_changed.length == 1 ? '' : 's'}'),
                ),
              ),
            ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(children: [
            IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event),
                label: Text('${['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][_date.weekday - 1]}, ${_iso(_date)}'),
              ),
            ),
            IconButton(onPressed: _date.isBefore(DateTime.now().subtract(const Duration(days: 0))) ? () => _shift(1) : null, icon: const Icon(Icons.chevron_right)),
          ]),
        ),
        if (!_loading && (_holiday != null || !_working))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Card(
              color: Colors.orange.withOpacity(0.14),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_holiday != null ? 'Holiday: $_holiday' : 'This is not a working day.', style: t.bodyMedium),
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: _staff.length,
                      itemBuilder: (_, i) {
                        final s = _staff[i];
                        final st = (s['status'] ?? '').toString();
                        final needIn = st == 'present' || st == 'partial';
                        return Card(
                          margin: const EdgeInsets.only(top: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(s['name'].toString(), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 8),
                              PickField<String>(
                                value: st,
                                decoration: const InputDecoration(labelText: 'Status'),
                                items: [for (final e in _labels.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                                onChanged: (v) => setState(() {
                                  s['status'] = v ?? '';
                                  _changed.add(s['id'] as int);
                                }),
                              ),
                              if (needIn) ...[
                                const SizedBox(height: 8),
                                Row(children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => _pickTime(s, 'sign_in'),
                                      child: Text((s['sign_in'] ?? '').toString().isEmpty ? 'Sign in time' : 'In ${s['sign_in']}'),
                                    ),
                                  ),
                                  if (st == 'present') ...[
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () => _pickTime(s, 'sign_out'),
                                        child: Text((s['sign_out'] ?? '').toString().isEmpty ? 'Sign out time' : 'Out ${s['sign_out']}'),
                                      ),
                                    ),
                                  ],
                                ]),
                              ],
                            ]),
                          ),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}
