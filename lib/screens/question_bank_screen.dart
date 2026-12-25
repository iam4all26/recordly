import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'ai_exam_screen.dart';
import 'widgets.dart';

Widget _qbHeader(BuildContext context, String title, String subtitle, IconData icon) {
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
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

/// Question bank history: saved AI exams. View, download the PDF or delete (admin: any, others: their own).
class QuestionBankScreen extends ConsumerStatefulWidget {
  const QuestionBankScreen({super.key});

  @override
  ConsumerState<QuestionBankScreen> createState() => _QuestionBankScreenState();
}

class _QuestionBankScreenState extends ConsumerState<QuestionBankScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [], _terms = [], _classes = [], _subjects = [];
  bool _canPickTerm = false;
  int? _termId, _classId, _subjectId;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  String _msg(Object e, String fallback) => e is ApiException ? (e.isNetwork ? 'No connection. Check your internet and try again.' : e.message) : fallback;

  Future<void> _boot() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'lessons/classes') as Map);
      _classes = ((d['classes'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {}
    await _load();
  }

  Future<void> _pickClass(int? id) async {
    setState(() {
      _classId = id;
      _subjectId = null;
      _subjects = [];
    });
    if (id != null) {
      try {
        final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'lessons/subjects', query: {'class_id': id}) as Map);
        _subjects = ((d['subjects'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } catch (_) {}
    }
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = <String, dynamic>{};
      if (_termId != null) q['term_id'] = _termId;
      if (_classId != null) q['class_id'] = _classId;
      if (_subjectId != null) q['subject_id'] = _subjectId;
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'ai/questions/history', query: q) as Map);
      _items = ((d['items'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _terms = ((d['terms'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _canPickTerm = d['can_pick_term'] == true;
    } catch (e) {
      _error = _msg(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pdf(Map<String, dynamic> it) async {
    final err = await aiExamSavePdf(ref, 'GET', query: {'id': it['id']});
    if (mounted) _snack(err ?? 'PDF saved.');
  }

  Future<void> _word(Map<String, dynamic> it) async {
    final err = await aiExamSaveWord(ref, 'GET', query: {'id': it['id']});
    if (mounted) _snack(err ?? 'Word file saved.');
  }

  Future<void> _delete(Map<String, dynamic> it) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this exam?'),
        content: Text('${it['subject']} - ${it['class']} will be removed from the Question Bank.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'ai/questions/delete', body: {'id': it['id']});
      _items.removeWhere((x) => x['id'] == it['id']);
      if (mounted) setState(() {});
      _snack('Exam deleted.');
    } catch (e) {
      _snack(_msg(e, 'Could not delete.'));
    }
  }

  String _date(dynamic v) {
    final s = '$v';
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  Widget _card(Map<String, dynamic> it) {
    final cs = Theme.of(context).colorScheme;
    final topics = ((it['topics'] as List?) ?? const []).join(', ');
    final type = '${it['type']}' == 'essay' ? 'Theory' : '${it['type']}'.isEmpty ? '' : '${it['type']}'[0].toUpperCase() + '${it['type']}'.substring(1);
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ExamViewScreen(id: (it['id'] as num).toInt(), title: '${it['subject']}'))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${it['subject']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            Text('${it['count']} Qs', style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary)),
          ]),
          const SizedBox(height: 4),
          Text('${it['class']}  |  ${it['term']}  |  $type', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          if (topics.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(topics, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
          ],
          const SizedBox(height: 6),
          Text('${_date(it['created_at'])}${it['author'] != null ? '  |  ${it['author']}' : ''}', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          const SizedBox(height: 8),
          Row(children: [
            TextButton.icon(onPressed: () => _pdf(it), icon: const Icon(Icons.picture_as_pdf, size: 18), label: const Text('PDF')),
            TextButton.icon(onPressed: () => _word(it), icon: const Icon(Icons.description_outlined, size: 18), label: const Text('Word')),
            const Spacer(),
            IconButton(onPressed: () => _delete(it), icon: Icon(Icons.delete_outline, color: Colors.red.shade700)),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(children: [
        _qbHeader(context, 'Question Bank', 'Saved AI exams: view, print or delete', Icons.history),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              if (_canPickTerm)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: PickField<int>(
                    value: _termId,
                    decoration: const InputDecoration(labelText: 'Term'),
                    onClear: () {
                      _termId = null;
                      _load();
                    },
                    items: [for (final t in _terms) DropdownMenuItem<int>(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
                    onChanged: (v) {
                      setState(() => _termId = v);
                      _load();
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: PickField<int>(
                  value: _classId,
                  decoration: const InputDecoration(labelText: 'Class'),
                  onClear: () => _pickClass(null),
                  items: [for (final c in _classes) DropdownMenuItem<int>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
                  onChanged: _pickClass,
                ),
              ),
              if (_classId != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: PickField<int>(
                    value: _subjectId,
                    decoration: const InputDecoration(labelText: 'Subject'),
                    onClear: () {
                      _subjectId = null;
                      _load();
                    },
                    items: [for (final s in _subjects) DropdownMenuItem<int>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
                    onChanged: (v) {
                      setState(() => _subjectId = v);
                      _load();
                    },
                  ),
                ),
              if (_error != null) ErrorBox(_error!),
              if (_loading)
                const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
              else if (_items.isEmpty && _error == null)
                Padding(
                  padding: const EdgeInsets.all(30),
                  child: Center(child: Text('No saved exams yet.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
                )
              else
                ..._items.map(_card),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _ExamViewScreen extends ConsumerStatefulWidget {
  final int id;
  final String title;
  const _ExamViewScreen({required this.id, required this.title});

  @override
  ConsumerState<_ExamViewScreen> createState() => _ExamViewScreenState();
}

class _ExamViewScreenState extends ConsumerState<_ExamViewScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'ai/questions/item', query: {'id': widget.id}) as Map);
    } on ApiException catch (e) {
      _error = e.isNetwork ? 'No connection. Check your internet and try again.' : e.message;
    } catch (_) {
      _error = 'Could not load. Please try again.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pdf() async {
    final err = await aiExamSavePdf(ref, 'GET', query: {'id': widget.id});
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'PDF saved.')));
  }

  Future<void> _word() async {
    final err = await aiExamSaveWord(ref, 'GET', query: {'id': widget.id});
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Word file saved.')));
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      body: Column(children: [
        _qbHeader(context, widget.title, d == null ? 'Saved exam' : '${d['class']}  |  ${d['term']}', Icons.quiz),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                  if (_error != null) ErrorBox(_error!),
                  if (d != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(onPressed: _pdf, icon: const Icon(Icons.picture_as_pdf), label: const Text('Download PDF')),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(onPressed: _word, icon: const Icon(Icons.description_outlined), label: const Text('Download Word')),
                    ),
                    const SizedBox(height: 14),
                    ExamQuestionsView(questions: d['questions']),
                  ],
                ]),
        ),
      ]),
    );
  }
}
