import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/file_export.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import '../screens/widgets.dart';

/// The result report of one CBT exam: summary, score spread, subject averages, every student and every question.
/// Same report as the website (cbt/cbt_report.php). The CSV button saves a file that opens in Excel.
class CbtReportScreen extends ConsumerStatefulWidget {
  final int examId;
  final String title;
  const CbtReportScreen({super.key, required this.examId, required this.title});
  @override
  ConsumerState<CbtReportScreen> createState() => _CbtReportScreenState();
}

class _CbtReportScreenState extends ConsumerState<CbtReportScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  String? _error;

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
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'cbt/report', query: {'exam_id': widget.examId}) as Map);
      if (!mounted) return;
      setState(() {
        _d = d;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : 'Could not load. Check your connection.';
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> _list(String key) => [for (final x in (_d?[key] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];

  String _pc(dynamic v) {
    if (v == null) return '-';
    final n = (v as num).toDouble();
    return n == n.roundToDouble() ? '${n.toInt()}%' : '${n.toStringAsFixed(1)}%';
  }

  Widget _stat(String label, String value, Color color) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      ),
    );
  }

  Widget _heading(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      );

  Widget _student(Map<String, dynamic> r) {
    final cs = Theme.of(context).colorScheme;
    final status = '${r['status']}';
    final done = status == 'completed';
    final subjects = [for (final x in (r['subjects'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    final warnings = (r['warnings'] as num?)?.toInt() ?? 0;
    final sub = done
        ? '${r['correct']} of ${r['total']} correct${warnings > 0 ? '  |  $warnings warning${warnings == 1 ? '' : 's'}' : ''}'
        : (status == 'ongoing' ? 'Still writing' : 'Did not start');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: CircleAvatar(
          radius: 16,
          backgroundColor: cs.primary.withValues(alpha: 0.12),
          child: Text(done ? '${r['position']}' : '-', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.primary)),
        ),
        title: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(sub, style: TextStyle(color: warnings > 0 ? Colors.orange.shade800 : cs.onSurfaceVariant, fontSize: 12.5)),
        trailing: Text(done ? _pc(r['percent']) : '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ('${r['reg_number']}'.isNotEmpty) Text('Reg number: ${r['reg_number']}', style: TextStyle(color: cs.onSurfaceVariant)),
          if (done)
            for (final s in subjects)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  Expanded(child: Text('${s['name']}')),
                  Text('${s['correct']}/${s['total']}  ${_pc(s['percent'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
          if (r['mark'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Mark recorded: ${r['mark']} / ${r['mark_max']}')),
          if ('${r['ended_by']}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Ended by: ${r['ended_by']}')),
          if ('${r['started_at']}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Started: ${r['started_at']}', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12))),
        ],
      ),
    );
  }

  Widget _question(Map<String, dynamic> q) {
    final cs = Theme.of(context).colorScheme;
    final level = '${q['level']}';
    final color = level == 'Hard' ? Colors.red.shade700 : (level == 'Easy' ? Colors.green.shade700 : cs.onSurfaceVariant);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${q['no']}. ${q['text']}', style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('${q['subject']}  |  ${q['type']}  |  ${q['correct']} of ${q['answered']} answered right', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_pc(q['percent']), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            if (level.isNotEmpty) Text(level, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
          ]),
        ]),
      ),
    );
  }

  Widget _body() {
    final cs = Theme.of(context).colorScheme;
    final d = _d!;
    final s = Map<String, dynamic>.from(d['summary'] as Map);
    final bands = _list('bands');
    final maxBand = bands.fold<int>(1, (m, b) => ((b['count'] as num).toInt() > m) ? (b['count'] as num).toInt() : m);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 28), children: [
      Text('${(d['exam'] as Map)['class_name']}  |  ${s['questions']} questions', style: TextStyle(color: cs.onSurfaceVariant)),
      const SizedBox(height: 10),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.35,
        children: [
          _stat('Submitted', '${s['completed']} / ${s['students']}', cs.onSurface),
          _stat('Average', _pc(s['average']), cs.primary),
          _stat('Passed (50%+)', _pc(s['pass_rate']), Colors.green.shade700),
          _stat('Highest', _pc(s['highest']), cs.onSurface),
          _stat('Lowest', _pc(s['lowest']), cs.onSurface),
          _stat('Got warnings', '${s['flagged']}', Colors.orange.shade800),
        ],
      ),
      if (((s['ongoing'] as num?) ?? 0) > 0 || ((s['not_started'] as num?) ?? 0) > 0)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('${s['ongoing']} still writing, ${s['not_started']} did not start. Averages count only students who submitted.', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ),
      _heading('Score spread'),
      for (final b in bands)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            SizedBox(width: 64, child: Text('${b['label']}', style: const TextStyle(fontSize: 13))),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: ((b['count'] as num).toInt()) / maxBand, minHeight: 14, backgroundColor: cs.primary.withValues(alpha: 0.10)),
              ),
            ),
            SizedBox(width: 34, child: Text('${b['count']}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800))),
          ]),
        ),
      _heading('Subject averages'),
      for (final x in _list('subjects'))
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Expanded(child: Text('${x['name']}  (${x['questions']} questions)')),
            Text(_pc(x['average']), style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
        ),
      _heading('Students'),
      for (final r in _list('students')) _student(r),
      _heading('Question analysis'),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text('Share of submitted students who got each question right. Hard questions (under 40%) are worth a second look.', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
      ),
      for (final q in _list('questions')) _question(q),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Report: ${widget.title}'),
        actions: [
          PdfButton(
            path: 'cbt/report/pdf',
            query: () => {'exam_id': widget.examId},
            dialogTitle: 'Save CBT report PDF',
            enabled: _d != null,
          ),
          FileExportButton(
            path: 'cbt/report',
            query: () => {'exam_id': widget.examId, 'format': 'csv'},
            dialogTitle: 'Save CBT report',
            extension: 'csv',
            tooltip: 'Save as CSV (opens in Excel)',
            label: 'CSV',
            enabled: _d != null,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(padding: const EdgeInsets.all(16), children: [ErrorBox(_error!)])
                : _body(),
      ),
    );
  }
}
