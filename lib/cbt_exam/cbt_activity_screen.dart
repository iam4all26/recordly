import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import '../screens/widgets.dart';

/// Who did what in CBT and when: exams, codes, start over, time added, offline packs and more.
/// Opened for the whole school, or for one exam when [examId] is given.
class CbtActivityScreen extends ConsumerStatefulWidget {
  final int examId;
  final String? title;
  const CbtActivityScreen({super.key, this.examId = 0, this.title});
  @override
  ConsumerState<CbtActivityScreen> createState() => _CbtActivityScreenState();
}

class _CbtActivityScreenState extends ConsumerState<CbtActivityScreen> {
  final List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _more = false;
  String? _error;
  int _next = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _next = 0;
      });
    }
    try {
      final q = <String, dynamic>{'limit': 60};
      if (widget.examId > 0) q['exam_id'] = widget.examId;
      if (!reset && _next > 0) q['before'] = _next;
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'cbt/activity', query: q) as Map);
      final list = [for (final x in (d['items'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(list);
        _next = (d['next_before'] as num?)?.toInt() ?? 0;
        _more = _next > 0;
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

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  String _when(String s) {
    final d = DateTime.tryParse(s.replaceFirst(' ', 'T'));
    if (d == null) return s;
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${_months[d.month - 1]} ${d.year}, $h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _role(String r) => r.isEmpty ? '' : r.replaceAll('_', ' ');

  Widget _tile(Map<String, dynamic> x) {
    final cs = Theme.of(context).colorScheme;
    final action = '${x['action']}';
    final risky = action.endsWith('.reset') || action.endsWith('.delete') || action.endsWith('.new_code') || action.endsWith('.reopen');
    final lines = <String>[
      if ('${x['exam']}'.isNotEmpty && widget.examId == 0) '${x['exam']}',
      if ('${x['student']}'.isNotEmpty) 'Student: ${x['student']}',
      if (x['minutes'] != null) '${x['minutes']} minutes',
      if ('${x['reason']}'.isNotEmpty) 'Reason: ${x['reason']}',
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${x['what']}', style: TextStyle(fontWeight: FontWeight.w800, color: risky ? Colors.red.shade700 : cs.onSurface))),
          ]),
          for (final l in lines) Padding(padding: const EdgeInsets.only(top: 3), child: Text(l, style: TextStyle(color: cs.onSurfaceVariant))),
          const SizedBox(height: 6),
          Text('${x['user']}${_role('${x['role']}').isEmpty ? '' : ' (${_role('${x['role']}')})'}  |  ${_when('${x['when']}')}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title == null ? 'CBT activity' : 'Activity: ${widget.title}'), actions: [
        PdfButton(
          path: 'cbt/activity/pdf',
          query: () => {if (widget.examId > 0) 'exam_id': widget.examId},
          dialogTitle: 'Save CBT activity PDF',
          enabled: !_loading && _items.isNotEmpty,
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(padding: const EdgeInsets.all(16), children: [ErrorBox(_error!)])
                : _items.isEmpty
                    ? ListView(padding: const EdgeInsets.all(24), children: const [SizedBox(height: 80), Center(child: Text('Nothing has been done yet.'))])
                    : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                        for (final x in _items) _tile(x),
                        if (_more)
                          OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: () => _load(), child: const Text('Load more')),
                      ]),
      ),
    );
  }
}
