import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'question_bank_screen.dart';
import 'widgets.dart';

/// Standard header: back tile, title, subtitle and a large faint icon.
Widget _aiHeader(BuildContext context, String title, String subtitle, IconData icon, {Widget? action}) {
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
          if (action != null) action else Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

/// Asks the server for the exam paper as a Word file (same paper and answer key as the website's Word export) and saves it.
Future<String?> aiExamSaveWord(WidgetRef ref, String method, {Map<String, dynamic>? query, Map<String, dynamic>? body}) async {
  try {
    final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed(method, 'ai/questions/word', query: query, body: body) as Map);
    final saved = await saveDownload(
      dialogTitle: 'Save exam (Word)',
      fileName: '${d['filename']}',
      allowedExtensions: const ['docx'],
      bytes: base64Decode('${d['file']}'),
    );
    return saved == null ? 'Not saved.' : null;
  } on ApiException catch (e) {
    return e.isNetwork ? 'No connection. Check your internet and try again.' : e.message;
  } catch (_) {
    return 'The Word file could not be saved.';
  }
}

/// Asks the server for the exam paper PDF (same paper and answer key as the website) and saves it.
Future<String?> aiExamSavePdf(WidgetRef ref, String method, {Map<String, dynamic>? query, Map<String, dynamic>? body}) async {
  try {
    final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed(method, 'ai/questions/pdf', query: query, body: body) as Map);
    final saved = await saveDownload(
      dialogTitle: 'Save exam PDF',
      fileName: '${d['filename']}',
      allowedExtensions: const ['pdf'],
      bytes: base64Decode('${d['pdf']}'),
    );
    return saved == null ? 'Not saved.' : null;
  } on ApiException catch (e) {
    return e.isNetwork ? 'No connection. Check your internet and try again.' : e.message;
  } catch (_) {
    return 'The PDF could not be saved.';
  }
}

/// Shows generated or saved questions with their answers. [questions] is a list, or {objective: [], oral: []}.
class ExamQuestionsView extends StatelessWidget {
  final dynamic questions;
  const ExamQuestionsView({super.key, required this.questions});

  static String _text(dynamic v) => '${v ?? ''}'.replaceAll(RegExp(r'<[^>]*>'), '').trim();

  Widget _section(BuildContext context, String title) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6, bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
      child: Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
    );
  }

  Widget _q(BuildContext context, int n, Map<String, dynamic> q) {
    final cs = Theme.of(context).colorScheme;
    final opt = q['opt'] is Map ? Map<String, dynamic>.from(q['opt'] as Map) : null;
    final ans = _text(q['ans'] ?? q['answer'] ?? q['a']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$n.  ', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
          Expanded(child: Text(_text(q['q'] ?? q['question']), style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35))),
        ]),
        const SizedBox(height: 8),
        if (opt != null)
          ...opt.entries.map((e) {
            final right = e.key == ans;
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: right ? Colors.green.withValues(alpha: 0.12) : cs.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: right ? Colors.green.shade600 : Colors.transparent),
              ),
              child: Text('${e.key}.  ${_text(e.value)}', style: TextStyle(fontWeight: right ? FontWeight.w700 : FontWeight.w500)),
            );
          })
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
            child: Text('Answer: ${ans.isEmpty ? 'Answer not generated' : ans}', style: TextStyle(color: Colors.blue.shade800, height: 1.35)),
          ),
      ]),
    );
  }

  List<Widget> _list(BuildContext context, dynamic list) {
    final out = <Widget>[];
    var n = 1;
    for (final e in (list as List? ?? const [])) {
      if (e is Map) out.add(_q(context, n++, Map<String, dynamic>.from(e)));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final q = questions;
    if (q is Map) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _section(context, 'SECTION A: OBJECTIVES'),
        ..._list(context, q['objective']),
        _section(context, 'SECTION B: THEORY'),
        ..._list(context, q['oral']),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: _list(context, q));
  }
}

/// AI exam generator: pick class, subject and topics, choose the structure, and the AI writes the exam and answer key.
class AiExamScreen extends ConsumerStatefulWidget {
  const AiExamScreen({super.key});

  @override
  ConsumerState<AiExamScreen> createState() => _AiExamScreenState();
}

class _AiExamScreenState extends ConsumerState<AiExamScreen> {
  bool _loading = true, _busy = false, _saving = false, _topicsLoading = false, _saved = false;
  String? _error, _notice;
  List<Map<String, dynamic>> _classes = [], _subjects = [], _topics = [], _terms = [];
  int _termId = 1;
  int? _classId, _subjectId;
  bool _custom = false, _manual = false;
  final _customSubject = TextEditingController();
  final _manualTopics = TextEditingController();
  final _manualContext = TextEditingController();
  final _count = TextEditingController(text: '10');
  final _objCount = TextEditingController(text: '10');
  final _oralCount = TextEditingController(text: '5');
  final Set<int> _picked = {};
  String _type = 'objective';
  int _opts = 4;
  Map<String, dynamic>? _result; // questions, type, subject, class, topics, count

  bool get _isAdmin => ref.read(appProvider).profile?.isAdmin ?? false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _customSubject.dispose();
    _manualTopics.dispose();
    _manualContext.dispose();
    _count.dispose();
    _objCount.dispose();
    _oralCount.dispose();
    super.dispose();
  }

  String _msg(Object e, String fallback) => e is ApiException ? (e.isNetwork ? 'No connection. Check your internet and try again.' : e.message) : fallback;

  Future<void> _init() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'lessons/classes') as Map);
      _classes = ((d['classes'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _terms = ((d['terms'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _termId = (d['current_term_id'] as num?)?.toInt() ?? 1;
    } catch (e) {
      _error = _msg(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  String _termName(int id) {
    for (final t in _terms) {
      if ((t['id'] as num?)?.toInt() == id) return '${t['name']}';
    }
    return 'Term $id';
  }

  Future<void> _pickClass(int? id) async {
    setState(() {
      _classId = id;
      _subjectId = null;
      _subjects = [];
      _topics = [];
      _picked.clear();
    });
    if (id == null) return;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'lessons/subjects', query: {'class_id': id}) as Map);
      _subjects = ((d['subjects'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      _notice = _msg(e, 'Could not load subjects.');
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadTopics() async {
    if (_classId == null || _subjectId == null) return;
    setState(() {
      _topicsLoading = true;
      _topics = [];
      _picked.clear();
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'ai/questions/topics',
          query: {'class_id': _classId, 'subject_id': _subjectId, 'term_id': _termId}) as Map);
      _topics = ((d['topics'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      _notice = _msg(e, 'Could not load topics.');
    }
    if (mounted) setState(() => _topicsLoading = false);
  }

  int _n(TextEditingController c, int d) {
    final v = int.tryParse(c.text.trim()) ?? d;
    return v < 1 ? 1 : (v > 50 ? 50 : v);
  }

  Future<void> _generate() async {
    setState(() => _notice = null);
    if (_classId == null) return setState(() => _notice = 'Choose a class.');
    if (_custom) {
      if (_customSubject.text.trim().isEmpty) return setState(() => _notice = 'Enter the custom subject name.');
    } else if (_subjectId == null) {
      return setState(() => _notice = 'Choose a subject.');
    }
    final useManual = _manual || _custom;
    if (useManual && _manualTopics.text.trim().isEmpty) return setState(() => _notice = 'Enter the topics, separated by commas.');
    if (!useManual && _picked.isEmpty) return setState(() => _notice = 'Select at least one topic or use manual entry.');
    setState(() {
      _busy = true;
      _result = null;
      _saved = false;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'ai/questions/generate', body: {
        'class_id': _classId,
        'subject_id': _custom ? 0 : _subjectId,
        'subject': _custom ? _customSubject.text.trim() : '',
        'term_id': _termId,
        'topic_ids': useManual ? <int>[] : _picked.toList(),
        'topics': useManual ? _manualTopics.text.trim() : '',
        'context': useManual ? _manualContext.text : '',
        'type': _type,
        'count': _n(_count, 10),
        'obj_count': _n(_objCount, 10),
        'oral_count': _n(_oralCount, 5),
        'options_count': _opts,
      }) as Map);
      _result = d;
    } catch (e) {
      _notice = _msg(e, 'The exam could not be made. Please try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    final r = _result;
    if (r == null || _saved) return;
    setState(() => _saving = true);
    try {
      await ref.read(appProvider.notifier).authed('POST', 'ai/questions/save', body: {
        'term_id': _termId,
        'class_id': _classId,
        'subject_id': _custom ? 0 : _subjectId,
        'topics': r['topics'],
        'type': r['type'],
        'questions': r['questions'],
      });
      _saved = true;
      _notice = 'Saved to the Question Bank.';
    } catch (e) {
      _notice = _msg(e, 'Could not save. Please try again.');
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _pdf() async {
    final r = _result;
    if (r == null) return;
    final err = await aiExamSavePdf(ref, 'POST', body: {'questions': r['questions'], 'subject': r['subject'], 'class': r['class'], 'type': r['type']});
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'PDF saved.')));
  }

  Future<void> _word() async {
    final r = _result;
    if (r == null) return;
    final err = await aiExamSaveWord(ref, 'POST', body: {'questions': r['questions'], 'subject': r['subject'], 'class': r['class'], 'type': r['type']});
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ?? 'Word file saved.')));
  }

  Widget _card(List<Widget> children) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _num(TextEditingController c, String label) => Expanded(
        child: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label),
        ),
      );

  Widget _form() {
    final cs = Theme.of(context).colorScheme;
    final useManual = _manual || _custom;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _card([
        if (_isAdmin)
          PickField<int>(
            value: _termId,
            decoration: const InputDecoration(labelText: 'Term'),
            items: [for (final t in _terms) DropdownMenuItem<int>(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _termId = v);
              _loadTopics();
            },
          )
        else
          InfoChip('Term: ${_termName(_termId)}'),
        const SizedBox(height: 12),
        PickField<int>(
          value: _classId,
          decoration: const InputDecoration(labelText: 'Class'),
          items: [for (final c in _classes) DropdownMenuItem<int>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
          onChanged: _pickClass,
        ),
        const SizedBox(height: 12),
        if (_custom)
          TextField(controller: _customSubject, decoration: const InputDecoration(labelText: 'Custom subject', hintText: 'e.g. Advanced Robotics'))
        else
          PickField<int>(
            value: _subjectId,
            decoration: InputDecoration(labelText: 'Subject', helperText: _classId == null ? 'Choose a class first' : null),
            items: [for (final s in _subjects) DropdownMenuItem<int>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
            onChanged: _classId == null
                ? null
                : (v) {
                    setState(() => _subjectId = v);
                    _loadTopics();
                  },
          ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => setState(() {
              _custom = !_custom;
              _picked.clear();
            }),
            child: Text(_custom ? 'Use a class subject' : 'Enter custom subject'),
          ),
        ),
      ]),
      _card([
        Row(children: [
          const Expanded(child: Text('Topics', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          if (!useManual && _topics.isNotEmpty)
            TextButton(
              onPressed: () => setState(() {
                if (_picked.length == _topics.length) {
                  _picked.clear();
                } else {
                  _picked
                    ..clear()
                    ..addAll(_topics.map((t) => (t['id'] as num).toInt()));
                }
              }),
              child: Text(_picked.length == _topics.length ? 'Clear all' : 'Select all'),
            ),
        ]),
        if (!useManual) ...[
          if (_topicsLoading)
            const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
          else if (_topics.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_subjectId == null ? 'Choose a class and subject to load topics.' : 'No topics found for this subject and term. Use manual entry.',
                  style: TextStyle(color: cs.onSurfaceVariant)),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final t in _topics)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _picked.contains((t['id'] as num).toInt()),
                      onChanged: (v) => setState(() {
                        final id = (t['id'] as num).toInt();
                        v == true ? _picked.add(id) : _picked.remove(id);
                      }),
                      title: Text('${t['title']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('Week ${t['week']}${t['has_notes'] == true ? '  |  has lesson note' : ''}', style: const TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ),
        ],
        if (useManual) ...[
          const SizedBox(height: 6),
          TextField(controller: _manualTopics, decoration: const InputDecoration(labelText: 'Topics', hintText: 'e.g. Algebra, Calculus')),
          const SizedBox(height: 10),
          TextField(controller: _manualContext, maxLines: 3, decoration: const InputDecoration(labelText: 'Context notes (optional)')),
        ],
        if (!_custom)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => setState(() => _manual = !_manual), child: Text(_manual ? 'Pick from topics' : 'Manual entry')),
          ),
      ]),
      _card([
        const Text('Exam structure', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 10),
        PickField<String>(
          value: _type,
          decoration: const InputDecoration(labelText: 'Type'),
          items: const [
            DropdownMenuItem(value: 'objective', child: Text('Objective only')),
            DropdownMenuItem(value: 'essay', child: Text('Theory / Oral only')),
            DropdownMenuItem(value: 'mixed', child: Text('Mixed (Objective + Theory)')),
          ],
          onChanged: (v) => setState(() => _type = v ?? 'objective'),
        ),
        const SizedBox(height: 12),
        if (_type == 'mixed')
          Row(children: [_num(_objCount, 'Objective count'), const SizedBox(width: 12), _num(_oralCount, 'Theory count')])
        else
          Row(children: [_num(_count, 'Total questions')]),
        if (_type != 'essay') ...[
          const SizedBox(height: 12),
          PickField<int>(
            value: _opts,
            decoration: const InputDecoration(labelText: 'Objective options'),
            items: const [
              DropdownMenuItem(value: 3, child: Text('A - C (3 options)')),
              DropdownMenuItem(value: 4, child: Text('A - D (4 options)')),
              DropdownMenuItem(value: 5, child: Text('A - E (5 options)')),
            ],
            onChanged: (v) => setState(() => _opts = v ?? 4),
          ),
        ],
      ]),
      SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton.icon(
          onPressed: _busy ? null : _generate,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
          label: Text(_busy ? 'Generating, please wait...' : 'Generate exam'),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = _result;
    return Scaffold(
      body: Column(children: [
        _aiHeader(
          context,
          'AI Exam Generator',
          'Objective, theory or mixed exams with answer key',
          Icons.auto_awesome,
          action: Material(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const QuestionBankScreen())),
              child: const SizedBox(width: 44, height: 44, child: Icon(Icons.history, color: Colors.white)),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                  if (_error != null) ErrorBox(_error!),
                  if (_notice != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
                      child: Text(_notice!, style: TextStyle(color: cs.onSurface)),
                    ),
                  if (r == null) _form() else ...[
                    Text('${r['subject']}  |  ${r['class']}  |  ${'${r['type']}'.toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('${r['count']} questions', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: (_saving || _saved) ? null : _save,
                          icon: Icon(_saved ? Icons.check : Icons.save_alt),
                          label: Text(_saved ? 'Saved' : (_saving ? 'Saving...' : 'Save')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: OutlinedButton.icon(onPressed: _pdf, icon: const Icon(Icons.picture_as_pdf), label: const Text('PDF'))),
                      const SizedBox(width: 10),
                      Expanded(child: OutlinedButton.icon(onPressed: _word, icon: const Icon(Icons.description_outlined), label: const Text('Word'))),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _result = null;
                            _notice = null;
                          }),
                          icon: const Icon(Icons.tune),
                          label: const Text('Edit'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    ExamQuestionsView(questions: r['questions']),
                  ],
                ]),
        ),
      ]),
    );
  }
}
