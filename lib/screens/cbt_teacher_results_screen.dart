import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../cbt_exam/cbt_report_screen.dart';

/// A subject teacher or head teacher: the CBT exams they may open a result report for.
/// A teacher sees only their own subject in the report; a head teacher sees the whole report for the classes of their section.
class CbtTeacherResultsScreen extends ConsumerStatefulWidget {
  const CbtTeacherResultsScreen({super.key});

  @override
  ConsumerState<CbtTeacherResultsScreen> createState() => _CbtTeacherResultsState();
}

class _CbtTeacherResultsState extends ConsumerState<CbtTeacherResultsScreen> {
  List<Map<String, dynamic>> _exams = [];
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
      final d = await ref.read(appProvider.notifier).authed('GET', 'cbt/results/exams');
      final list = (d is Map && d['exams'] is List) ? d['exams'] as List : const [];
      if (!mounted) return;
      setState(() {
        _exams = [for (final e in list) Map<String, dynamic>.from(e as Map)];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('CBT results')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                Text('Open the result report of an exam. A teacher sees only the subject they teach.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                const SizedBox(height: 12),
                if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: Colors.red.shade700))),
                if (_error == null && _exams.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No CBT exams of yours yet.', style: TextStyle(color: cs.onSurfaceVariant)))),
                for (final e in _exams)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text('${e['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('${e['class']}  |  ${e['term']}  |  ${e['submitted']} submitted'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CbtReportScreen(examId: (e['id'] as num).toInt(), title: '${e['title']}'))),
                    ),
                  ),
              ]),
            ),
    );
  }
}
