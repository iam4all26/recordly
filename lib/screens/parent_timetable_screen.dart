import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard, RkPill, RkEmpty, RkPillTabs;
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// The child's class timetable (the school decides in the admin settings whether parents can see it).
class ParentTimetableScreen extends ConsumerStatefulWidget {
  final int studentId;
  const ParentTimetableScreen({super.key, this.studentId = 0});

  @override
  ConsumerState<ParentTimetableScreen> createState() => _ParentTimetableScreenState();
}

class _ParentTimetableScreenState extends ConsumerState<ParentTimetableScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  bool _pdfBusy = false;
  String? _error;
  late int _student = widget.studentId;
  int _day = 0;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
    final wd = DateTime.now().weekday; // 1 = Monday
    _day = wd - 1;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parent/timetable', query: {if (_student > 0) 'student_id': '$_student'}) as Map);
      _student = _n((_d!['child'] as Map)['id']).toInt();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pdf() async {
    setState(() => _pdfBusy = true);
    String? err;
    try {
      final d = await _ctrl.authed('GET', 'parent/timetable/pdf', query: {'student_id': '$_student'}) as Map;
      final saved = await saveDownload(
        dialogTitle: 'Save timetable',
        fileName: '${d['filename']}',
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The PDF could not be saved.';
    }
    if (!mounted) return;
    setState(() => _pdfBusy = false);
    if (err != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Widget _cell(Map<String, dynamic>? e, int period, String time) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    String title;
    String? sub;
    Color c;
    switch (e == null ? '' : '${e['kind']}') {
      case 'break':
        title = 'Break';
        c = Colors.green;
        break;
      case 'short_break':
        title = 'Short break';
        c = Colors.orange;
        break;
      case 'activity':
        title = 'Activity';
        c = Colors.purple;
        break;
      case 'practical':
        title = e!['subject'] == null ? 'Practical' : '${e['subject']}';
        sub = e['teacher'] == null ? null : '${e['teacher']}';
        c = Colors.blue;
        break;
      case 'lesson':
        title = e!['subject'] == null ? 'Lesson' : '${e['subject']}';
        sub = e['teacher'] == null ? null : '${e['teacher']}';
        c = cs.primary;
        break;
      default:
        title = 'Free';
        c = cs.outline;
    }
    return RkCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
          child: Text('$period', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: c)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: e == null ? cs.onSurfaceVariant : null)),
            if (sub != null) Text(sub, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ),
        if (time.isNotEmpty) RkPill(time, c),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final students = (d?['students'] as List? ?? const []).whereType<Map>().toList();
    final days = (d?['days'] as List? ?? const []).map((e) => '$e').toList();
    final entries = (d?['entries'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final timings = d?['timings'] is Map ? Map<String, dynamic>.from(d!['timings'] as Map) : <String, dynamic>{};
    final ppd = _n(d?['periods_per_day']).toInt();
    if (days.isNotEmpty && (_day < 0 || _day >= days.length)) _day = 0;
    final day = days.isEmpty ? '' : days[_day];
    final today = entries.where((e) => '${e['day']}' == day).toList();
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          RkHeader('Timetable',
              subtitle: d == null ? 'Your child\'s class timetable' : '${(d['child'] as Map)['name']}  |  ${(d['child'] as Map)['class_name']}  |  ${d['term']}',
              trailing: (d == null || _error != null)
                  ? null
                  : (_pdfBusy
                      ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)))
                      : IconButton(tooltip: 'Save as PDF', color: Colors.white, icon: const Icon(Icons.picture_as_pdf_outlined), onPressed: _pdf))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: _loading
                ? const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                : _error != null
                    ? ErrorBox(_error!)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                        if (entries.isEmpty)
                          const RkEmpty('The timetable for this class has not been published for this term yet.', icon: Icons.event_busy)
                        else ...[
                          RkPillTabs(labels: [for (final x in days) x.length > 3 ? x.substring(0, 3) : x], index: _day, onChanged: (i) => setState(() => _day = i)),
                          const SizedBox(height: 14),
                          for (var p = 1; p <= ppd; p++)
                            _cell(
                              today.cast<Map<String, dynamic>?>().firstWhere((e) => _n(e!['period']).toInt() == p, orElse: () => null),
                              p,
                              '${timings['$p'] ?? ''}',
                            ),
                        ],
                      ]),
          ),
        ]),
      ),
    );
  }
}
