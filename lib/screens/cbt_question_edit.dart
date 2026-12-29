import 'package:flutter/material.dart';

/// A form to fix one question of an exam: multiple choice, True / False, typed words or typed number.
/// Returns the body for POST cbt/questions/update, or null when cancelled. To show a picture, write its code
/// (for example [img:12]) from the "Question pictures" screen.
Future<Map<String, dynamic>?> showQuestionEditSheet(BuildContext context, Map<String, dynamic> q) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => _QuestionEditSheet(q: q),
  );
}

class _QuestionEditSheet extends StatefulWidget {
  final Map<String, dynamic> q;
  const _QuestionEditSheet({required this.q});

  @override
  State<_QuestionEditSheet> createState() => _QuestionEditSheetState();
}

class _QuestionEditSheetState extends State<_QuestionEditSheet> {
  late String _type;
  late String _answer;
  late String _tf;
  late final TextEditingController _text;
  late final TextEditingController _typed;
  late final TextEditingController _num;
  late final TextEditingController _margin;
  final Map<String, TextEditingController> _opt = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    final q = widget.q;
    _type = '${q['type'] ?? 'mcq'}';
    _answer = const ['A', 'B', 'C', 'D'].contains('${q['answer']}') ? '${q['answer']}' : 'A';
    _tf = '${q['answer']}' == 'B' && _type == 'tf' ? 'False' : 'True';
    _text = TextEditingController(text: '${q['text']}');
    _typed = TextEditingController(text: _type == 'typed' ? '${q['accept'] ?? ''}' : '');
    _num = TextEditingController(text: _type == 'num' ? '${q['accept'] ?? ''}' : '');
    _margin = TextEditingController(text: _type == 'num' ? '${q['margin'] ?? ''}' : '');
    for (final k in const ['a', 'b', 'c', 'd']) {
      _opt[k] = TextEditingController(text: _type == 'mcq' ? '${q[k] ?? ''}' : '');
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _typed.dispose();
    _num.dispose();
    _margin.dispose();
    for (final c in _opt.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (_text.text.trim().isEmpty) {
      setState(() => _error = 'Write the question.');
      return;
    }
    Navigator.pop(context, {
      'id': widget.q['id'],
      'qtype': _type,
      'question_text': _text.text.trim(),
      'option_a': _opt['a']!.text.trim(),
      'option_b': _opt['b']!.text.trim(),
      'option_c': _opt['c']!.text.trim(),
      'option_d': _opt['d']!.text.trim(),
      'correct_answer': _answer,
      'tf_answer': _tf,
      'typed_answers': _typed.text,
      'num_value': _num.text.trim(),
      'num_margin': _margin.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const Text('Edit question', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _type,
            decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'mcq', child: Text('Multiple choice (A to D)')),
              DropdownMenuItem(value: 'tf', child: Text('True / False')),
              DropdownMenuItem(value: 'typed', child: Text('Typed answer (words)')),
              DropdownMenuItem(value: 'num', child: Text('Typed answer (number)')),
            ],
            onChanged: (v) => setState(() => _type = v ?? 'mcq'),
          ),
          const SizedBox(height: 10),
          TextField(controller: _text, minLines: 2, maxLines: 6, decoration: const InputDecoration(labelText: 'Question', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          if (_type == 'mcq') ...[
            for (final k in const ['a', 'b', 'c', 'd'])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(controller: _opt[k], decoration: InputDecoration(labelText: 'Option ${k.toUpperCase()} (text, or a picture code)', border: const OutlineInputBorder())),
              ),
            DropdownButtonFormField<String>(
              value: _answer,
              decoration: const InputDecoration(labelText: 'Correct answer', border: OutlineInputBorder()),
              items: [for (final k in const ['A', 'B', 'C', 'D']) DropdownMenuItem(value: k, child: Text(k))],
              onChanged: (v) => setState(() => _answer = v ?? 'A'),
            ),
          ],
          if (_type == 'tf')
            DropdownButtonFormField<String>(
              value: _tf,
              decoration: const InputDecoration(labelText: 'Correct answer', border: OutlineInputBorder()),
              items: const [DropdownMenuItem(value: 'True', child: Text('True')), DropdownMenuItem(value: 'False', child: Text('False'))],
              onChanged: (v) => setState(() => _tf = v ?? 'True'),
            ),
          if (_type == 'typed')
            TextField(controller: _typed, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Accepted answers, one per line', border: OutlineInputBorder())),
          if (_type == 'num')
            Row(children: [
              Expanded(child: TextField(controller: _num, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Correct number', border: OutlineInputBorder()))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: _margin, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Margin', border: OutlineInputBorder()))),
            ]),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Colors.red.shade700))),
          const SizedBox(height: 14),
          FilledButton(onPressed: _save, child: const Text('Save question')),
        ]),
      ),
    );
  }
}
