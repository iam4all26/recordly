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

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  Widget _header(BuildContext context) {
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
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Mark Attendance', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Record attendance for staff', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.fact_check_outlined, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  static const _choices = [
    ('present', 'Present', Icons.check_circle, Color(0xFF12A150)),
    ('partial', 'In only', Icons.login, Color(0xFFF08A00)),
    ('absent', 'Absent', Icons.cancel_outlined, Color(0xFFD64545)),
    ('on_leave', 'On leave', Icons.beach_access_outlined, Color(0xFF2F7DE1)),
  ];

  Widget _choice(Map<String, dynamic> s, String st, (String, String, IconData, Color) c) {
    final on = st == c.$1;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() {
        s['status'] = on ? '' : c.$1;
        _changed.add(s['id'] as int);
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: on ? c.$4.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? c.$4 : Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(on ? Icons.check_circle : c.$3, size: 16, color: on ? c.$4 : Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(c.$2, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: on ? c.$4 : Theme.of(context).colorScheme.onSurface)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      bottomNavigationBar: _changed.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                  label: Text('Save Attendance (${_changed.length})'),
                ),
              ),
            ),
      body: Column(children: [
        _header(context),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
          child: Container(
            decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
            child: Row(children: [
              IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.calendar_month_outlined, color: cs.primary, size: 20),
                      const SizedBox(width: 8),
                      Text('${['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][_date.weekday - 1]}, ${_iso(_date)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ]),
                  ),
                ),
              ),
              IconButton(onPressed: _date.isBefore(DateTime.now()) ? () => _shift(1) : null, icon: const Icon(Icons.chevron_right)),
            ]),
          ),
        ),
        if (!_loading && (_holiday != null || !_working))
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                Icon(Icons.info_outline, color: Colors.amber.shade900, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(_holiday != null ? 'Holiday: $_holiday' : 'This is not a working day.', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
              ]),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                      itemCount: _staff.length,
                      itemBuilder: (_, i) {
                        final s = _staff[i];
                        final st = (s['status'] ?? '').toString();
                        final needIn = st == 'present' || st == 'partial';
                        final touched = _changed.contains(s['id']);
                        return Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: touched ? cs.primary.withValues(alpha: 0.6) : cs.outlineVariant.withValues(alpha: 0.6)),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              CircleAvatar(
                                radius: 20,
                                backgroundColor: cs.primary.withValues(alpha: 0.12),
                                child: Text(_ini(s['name'].toString()), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 13)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Text(s['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5))),
                              if (st.isEmpty) Text('Not marked', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                            ]),
                            const SizedBox(height: 10),
                            Wrap(spacing: 8, runSpacing: 8, children: [for (final c in _choices) _choice(s, st, c)]),
                            if (needIn) ...[
                              const SizedBox(height: 10),
                              Row(children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44)),
                                    onPressed: () => _pickTime(s, 'sign_in'),
                                    icon: const Icon(Icons.login, size: 18),
                                    label: Text((s['sign_in'] ?? '').toString().isEmpty ? 'Sign in time' : 'In ${s['sign_in']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                ),
                                if (st == 'present') ...[
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44)),
                                      onPressed: () => _pickTime(s, 'sign_out'),
                                      icon: const Icon(Icons.logout, size: 18),
                                      label: Text((s['sign_out'] ?? '').toString().isEmpty ? 'Sign out time' : 'Out ${s['sign_out']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                  ),
                                ],
                              ]),
                            ],
                          ]),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}
