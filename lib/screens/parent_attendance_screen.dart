import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard, RkPill, RkEmpty, RkPillTabs;
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// A child's attendance for a term (website parent/child_attendance.php).
class ParentAttendanceScreen extends ConsumerStatefulWidget {
  final int studentId;
  const ParentAttendanceScreen({super.key, this.studentId = 0});

  @override
  ConsumerState<ParentAttendanceScreen> createState() => _ParentAttendanceScreenState();
}

class _ParentAttendanceScreenState extends ConsumerState<ParentAttendanceScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  String? _error;
  late int _student = widget.studentId;
  int _session = 0;
  int _term = 0;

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
      _d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'parent/attendance', query: {
        if (_student > 0) 'student_id': '$_student',
        if (_session > 0) 'session_id': '$_session',
        if (_term > 0) 'term_id': '$_term',
      }) as Map);
      _student = _n((_d!['child'] as Map)['id']).toInt();
      _session = _n(_d!['session_id']).toInt();
      _term = _n(_d!['term_id']).toInt();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> _list(String k) => (_d?[k] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Color _color(String s) {
    switch (s) {
      case 'present':
        return Colors.green;
      case 'late':
        return Colors.orange;
      case 'absent':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  Widget _half(String label, String s) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: RkPill(s.isEmpty ? '$label -' : '$label $s', _color(s)),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final students = _list('students');
    final sessions = _list('sessions');
    final terms = _list('terms');
    final records = _list('records');
    final stats = _d?['stats'] is Map ? Map<String, dynamic>.from(_d!['stats'] as Map) : <String, dynamic>{};
    final pct = _n(stats['percentage']).toDouble();
    Widget stat(String label, String v, Color c) => Expanded(
          child: RkCard(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Column(children: [
              Text(v, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: c)),
              Text(label, textAlign: TextAlign.center, style: t.labelSmall),
            ]),
          ),
        );
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          RkHeader('Attendance', subtitle: _d == null ? 'Your child\'s attendance record' : '${(_d!['child'] as Map)['name']}  |  ${_d!['term_name']}'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (students.length > 1) ...[
                RkPillTabs(
                  labels: [for (final s in students) '${s['name']}'.split(' ').first],
                  index: students.indexWhere((s) => _n(s['id']).toInt() == _student).clamp(0, students.length - 1).toInt(),
                  onChanged: (i) {
                    _student = _n(students[i]['id']).toInt();
                    _load();
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (sessions.isNotEmpty)
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: sessions.any((x) => _n(x['id']).toInt() == _session) ? _session : null,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Session', border: OutlineInputBorder(), isDense: true),
                      items: [for (final s in sessions) DropdownMenuItem(value: _n(s['id']).toInt(), child: Text('${s['name']}'))],
                      onChanged: (v) {
                        _session = v ?? 0;
                        _term = 0;
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: terms.any((x) => _n(x['id']).toInt() == _term) ? _term : null,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Term', border: OutlineInputBorder(), isDense: true),
                      items: [for (final s in terms) DropdownMenuItem(value: _n(s['id']).toInt(), child: Text('${s['name']}'))],
                      onChanged: (v) {
                        _term = v ?? 0;
                        _load();
                      },
                    ),
                  ),
                ]),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                ErrorBox(_error!)
              else ...[
                RkCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(18),
                  child: Row(children: [
                    SizedBox(
                      width: 70,
                      height: 70,
                      child: Stack(alignment: Alignment.center, children: [
                        SizedBox(width: 70, height: 70, child: CircularProgressIndicator(value: pct / 100, strokeWidth: 7, backgroundColor: cs.surfaceContainerHighest)),
                        Text('${pct.round()}%', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                      ]),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Attendance rate', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                        Text('${_n(stats['present']).toInt() + _n(stats['late']).toInt()} of ${_n(stats['school_days']).toInt()} school days',
                            style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      ]),
                    ),
                  ]),
                ),
                Row(children: [
                  stat('Present', '${_n(stats['present']).toInt()}', Colors.green),
                  const SizedBox(width: 10),
                  stat('Late', '${_n(stats['late']).toInt()}', Colors.orange),
                  const SizedBox(width: 10),
                  stat('Absent', '${_n(stats['absent']).toInt()}', Colors.red),
                ]),
                const SizedBox(height: 14),
                const SectionTitle('Daily record'),
                if (records.isEmpty) const RkEmpty('No attendance has been recorded for this term.', icon: Icons.event_busy),
                for (final r in records)
                  RkCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [
                      Expanded(child: Text('${r['date']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
                      _half('AM', '${r['morning']}'),
                      _half('PM', '${r['afternoon']}'),
                    ]),
                  ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
