import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

class _Student {
  final int id;
  final String name;
  final String? reg;
  String? morning;
  String? afternoon;
  _Student(this.id, this.name, this.reg, this.morning, this.afternoon);
}

String _fmt(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String _pretty(DateTime d) => '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  List<Map<String, dynamic>> _classes = [];
  int? _classId;
  DateTime _date = DateTime.now();
  List<_Student> _students = [];
  String? _closed;
  bool _loadingClasses = true;
  bool _loadingDay = false;
  bool _saving = false;
  bool _dirty = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  Future<void> _loadClasses() async {
    setState(() {
      _loadingClasses = true;
      _error = null;
    });
    try {
      final d = await _ctrl.cachedGet('staff/classes', query: {'feature': 'attendance'});
      final list = ((d as Map)['classes'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _classes = list;
      if (list.isNotEmpty) _classId = list.first['id'] as int;
      _loadingClasses = false;
      if (mounted) setState(() {});
      if (_classId != null) await _loadDay();
    } on ApiException catch (e) {
      if (mounted) setState(() {
        _loadingClasses = false;
        _error = e.message;
      });
    }
  }

  Future<void> _loadDay() async {
    if (_classId == null) return;
    setState(() {
      _loadingDay = true;
      _error = null;
    });
    try {
      final d = await _ctrl.cachedGet('attendance/class',
          query: {'class_id': _classId, 'date': _fmt(_date)});
      final m = Map<String, dynamic>.from(d as Map);
      _closed = m['closed_reason']?.toString();
      _students = ((m['students'] as List?) ?? const []).map((e) {
        final r = Map<String, dynamic>.from(e as Map);
        return _Student(r['id'] as int, r['name'].toString(), r['reg_number']?.toString(),
            r['morning']?.toString(), r['afternoon']?.toString());
      }).toList();
      _dirty = false;
    } on ApiException catch (e) {
      _error = e.message;
      _students = [];
    }
    if (mounted) setState(() => _loadingDay = false);
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('You have marks that are not saved.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep editing')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Discard')),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _changeDate(DateTime d) async {
    if (d.isAfter(DateTime.now())) return;
    if (!await _confirmDiscard()) return;
    setState(() => _date = d);
    await _loadDay();
  }

  Future<void> _pickDate() async {
    final p = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (p != null) await _changeDate(p);
  }

  String _next(String? s) {
    switch (s) {
      case null:
        return 'present';
      case 'present':
        return 'late';
      case 'late':
        return 'absent';
      default:
        return 'present';
    }
  }

  void _markAll(String status) {
    setState(() {
      for (final s in _students) {
        s.morning = status;
        s.afternoon = status;
      }
      _dirty = true;
    });
  }

  int get _unset => _students.where((s) => s.morning == null || s.afternoon == null).length;

  Future<void> _save() async {
    if (_unset > 0) {
      _snack('$_unset student${_unset == 1 ? ' has' : 's have'} no mark yet. Tap Mark all present, then change the exceptions.');
      return;
    }
    setState(() => _saving = true);
    try {
      final queued = await _ctrl.sendQueued('attendance/save',
          label: 'Attendance ${_classes.firstWhere((c) => c['id'] == _classId, orElse: () => {'name': ''})['name']}, ${_fmt(_date)}',
          dedupeKey: 'attendance:$_classId:${_fmt(_date)}',
          body: {
        'class_id': _classId,
        'date': _fmt(_date),
        'entries': [
          for (final s in _students)
            {'student_id': s.id, 'morning': s.morning, 'afternoon': s.afternoon}
        ],
      });
      _dirty = false;
      _snack(queued
          ? 'No connection. Attendance is saved on this phone and will upload by itself.'
          : 'Attendance saved.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Color _color(BuildContext c, String? s) {
    switch (s) {
      case 'present':
        return Colors.green.shade600;
      case 'late':
        return Colors.orange.shade700;
      case 'absent':
        return Colors.red.shade600;
      default:
        return Theme.of(c).colorScheme.outline;
    }
  }

  String _label(String? s) {
    switch (s) {
      case 'present':
        return 'Present';
      case 'late':
        return 'Late';
      case 'absent':
        return 'Absent';
      default:
        return 'Not set';
    }
  }

    IconData _icon(String? s) {
    switch (s) {
      case 'present':
        return Icons.check_circle;
      case 'late':
        return Icons.schedule;
      case 'absent':
        return Icons.cancel;
      default:
        return Icons.radio_button_unchecked;
    }
  }

  Widget _chip(_Student s, bool morning) {
    final v = morning ? s.morning : s.afternoon;
    final c = _color(context, v);
    final tod = morning ? const Color(0xFFF59E0B) : const Color(0xFF6D5BD0);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: (_closed != null || _saving)
            ? null
            : () => setState(() {
                  if (morning) {
                    s.morning = _next(s.morning);
                  } else {
                    s.afternoon = _next(s.afternoon);
                  }
                  _dirty = true;
                }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.12),
            border: Border.all(color: c.withValues(alpha: v == null ? 0.25 : 0.6)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(morning ? Icons.wb_sunny_outlined : Icons.nightlight_round, size: 17, color: tod),
            const SizedBox(width: 5),
            Icon(_icon(v), size: 19, color: c),
            const SizedBox(width: 5),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(morning ? 'Morning' : 'Afternoon',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
                Text(_label(v), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 13)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback? onTap) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.primary.withValues(alpha: 0.10),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 44, height: 44, child: Icon(icon, color: onTap == null ? cs.outline : cs.primary)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isToday = _fmt(_date) == _fmt(DateTime.now());
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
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
                    child: Text('Take attendance', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                  ),
                  if (_classes.isNotEmpty)
                    Material(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _saving ? null : _pickDate,
                        child: const SizedBox(width: 44, height: 44, child: Icon(Icons.calendar_month, color: Colors.white)),
                      ),
                    ),
                ]),
              ),
            ),
          ),
          Expanded(
            child: _loadingClasses
                ? const Center(child: CircularProgressIndicator())
                : _classes.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: _error != null
                            ? ErrorBox(_error!)
                            : const Text('You are not assigned to any class. Please contact the school administrator.'),
                      )
                    : Column(children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: Column(children: [
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.12), blurRadius: 14, offset: const Offset(0, 5))],
                              ),
                              child: PickField<int>(
                                value: _classId,
                                decoration: const InputDecoration(labelText: 'Class', prefixIcon: Icon(Icons.layers_outlined)),
                                items: [
                                  for (final c in _classes)
                                    DropdownMenuItem(
                                      value: c['id'] as int,
                                      child: Text('${c['name']}  (${c['student_count']})'),
                                    ),
                                ],
                                onChanged: _saving
                                    ? null
                                    : (v) async {
                                        if (v == null || v == _classId) return;
                                        if (!await _confirmDiscard()) return;
                                        setState(() => _classId = v);
                                        await _loadDay();
                                      },
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(children: [
                              _roundBtn(Icons.chevron_left, _saving ? null : () => _changeDate(_date.subtract(const Duration(days: 1)))),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Material(
                                  color: cs.primary.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(22),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(22),
                                    onTap: _saving ? null : _pickDate,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                        Icon(Icons.calendar_today_outlined, size: 18, color: cs.primary),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(_pretty(_date) + (isToday ? ' (Today)' : ''),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
                                        ),
                                      ]),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              _roundBtn(Icons.chevron_right, (_saving || isToday) ? null : () => _changeDate(_date.add(const Duration(days: 1)))),
                            ]),
                          ]),
                        ),
                        if (_error != null)
                          Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)),
                        if (_closed != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: cs.errorContainer,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: cs.error.withValues(alpha: 0.25)),
                              ),
                              child: Row(children: [
                                Icon(Icons.error_outline, color: cs.onErrorContainer, size: 28),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('$_closed', style: TextStyle(color: cs.onErrorContainer, fontWeight: FontWeight.w800, fontSize: 16)),
                                    Text('Attendance is not taken on this day.', style: TextStyle(color: cs.onErrorContainer)),
                                  ]),
                                ),
                                Icon(Icons.event_busy, color: cs.onErrorContainer.withValues(alpha: 0.6), size: 34),
                              ]),
                            ),
                          ),
                        if (!_loadingDay && _students.isNotEmpty && _closed == null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Row(children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: LinearProgressIndicator(
                                    minHeight: 8,
                                    value: (_students.length - _unset) / _students.length,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text('${_students.length - _unset} of ${_students.length} marked', style: t.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                            ]),
                          ),
                        Expanded(
                          child: _loadingDay
                              ? const Center(child: CircularProgressIndicator())
                              : _students.isEmpty
                                  ? const Center(child: Text('No students in this class.'))
                                  : ListView.separated(
                                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                                      itemCount: _students.length,
                                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                                      itemBuilder: (_, i) {
                                        final s = _students[i];
                                        return Card(
                                          margin: EdgeInsets.zero,
                                          child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(children: [
                                                  PersonAvatar(name: s.name, radius: 21, studentId: s.id),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                                      Text(s.name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5)),
                                                      Text('No. ${i + 1}', style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                                                    ]),
                                                  ),
                                                ]),
                                                const SizedBox(height: 10),
                                                Row(children: [
                                                  _chip(s, true),
                                                  const SizedBox(width: 8),
                                                  _chip(s, false),
                                                ]),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                        ),
                        if (_students.isNotEmpty && _closed == null)
                          SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).cardTheme.color,
                                  borderRadius: BorderRadius.circular(26),
                                  border: Border.all(color: cs.primary.withValues(alpha: 0.12)),
                                  boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.2), blurRadius: 22, offset: const Offset(0, 8))],
                                ),
                                child: Row(children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                                      onPressed: _saving ? null : () => _markAll('present'),
                                      child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Mark all present')),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: _saving ? null : _save,
                                      child: _saving
                                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                                          : const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                              Icon(Icons.check, size: 20),
                                              SizedBox(width: 6),
                                              Text('Save'),
                                            ]),
                                    ),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                      ]),
          ),
        ]),
      ),
    );
  }
}
