import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';

/// Typed answers that were marked wrong. Accept one and everyone who typed it is marked again.
class CbtReviewScreen extends ConsumerStatefulWidget {
  final int examId;
  final String title;
  const CbtReviewScreen({super.key, required this.examId, required this.title});

  @override
  ConsumerState<CbtReviewScreen> createState() => _CbtReviewState();
}

class _CbtReviewState extends ConsumerState<CbtReviewScreen> {
  List<Map<String, dynamic>> _qs = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'cbt/review', query: {'exam_id': widget.examId});
      final list = (d is Map && d['questions'] is List) ? d['questions'] as List : const [];
      if (!mounted) return;
      setState(() {
        _qs = [for (final e in list) Map<String, dynamic>.from(e as Map)];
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

  Future<void> _accept(Map<String, dynamic> q, Map w) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Accept this answer?'),
        content: Text('"${w['answer']}" will count as correct, and the ${w['count']} student(s) who typed it are marked again. Marks only go up.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Accept')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'cbt/review', body: {'exam_id': widget.examId, 'question_id': q['id'], 'answer': w['answer']});
      final n = (d is Map ? d['remarked'] : 0) ?? 0;
      if (mounted) _snack('Accepted. $n student(s) marked again.');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('Typed answers: ${widget.title}', maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
              : _qs.isEmpty
                  ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('This exam has no typed-word questions.')))
                  : ListView(padding: const EdgeInsets.all(16), children: [
                      for (final q in _qs)
                        Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${q['text']}', style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3)),
                              const SizedBox(height: 4),
                              Text('Accepted now: ${(q['accept'] as List).join(' | ')}', style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.w700, fontSize: 12)),
                              if ((q['wrong'] as List).isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('No wrong answers to review.')),
                              for (final w in (q['wrong'] as List))
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Row(children: [
                                    Expanded(child: Text('${w['answer']}   typed by ${w['count']}', style: TextStyle(color: cs.onSurface))),
                                    OutlinedButton(
                                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                                      onPressed: _busy ? null : () => _accept(q, w as Map),
                                      child: const Text('Accept'),
                                    ),
                                  ]),
                                ),
                            ]),
                          ),
                        ),
                    ]),
    );
  }
}
