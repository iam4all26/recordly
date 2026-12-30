import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../screens/widgets.dart';

/// Admin: the rules of one CBT exam (minimum time and answers before Submit, shuffling) and the school-wide exam screen lock.
Future<void> showCbtRulesSheet(BuildContext context, {required int examId, required String title}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: _RulesBody(examId: examId, title: title),
    ),
  );
}

class _RulesBody extends ConsumerStatefulWidget {
  final int examId;
  final String title;
  const _RulesBody({required this.examId, required this.title});

  @override
  ConsumerState<_RulesBody> createState() => _RulesBodyState();
}

class _RulesBodyState extends ConsumerState<_RulesBody> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  int _duration = 0;
  int _questions = 0;
  bool _minPct = false;
  bool _ansPct = false;
  bool _shuffleQ = true;
  bool _shuffleO = false;
  bool _calc = true;
  bool _showResult = false;
  bool _autoSubmit = true;
  final _maxWarnings = TextEditingController(text: '3');
  String _lock = 'off';
  final _minMinutes = TextEditingController();
  final _minAnswered = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _minMinutes.dispose();
    _minAnswered.dispose();
    _maxWarnings.dispose();
    super.dispose();
  }

  void _fill(Map d) {
    _duration = (d['duration'] as num?)?.toInt() ?? 0;
    _questions = (d['question_total'] as num?)?.toInt() ?? 0;
    _minPct = d['min_minutes_mode'] == 'percent';
    _ansPct = d['min_answered_mode'] == 'percent';
    _minMinutes.text = '${(d['min_minutes_value'] as num?)?.toInt() ?? (d['min_minutes'] as num?)?.toInt() ?? 0}';
    _minAnswered.text = '${(d['min_answered_value'] as num?)?.toInt() ?? (d['min_answered'] as num?)?.toInt() ?? 0}';
    _shuffleQ = d['shuffle_questions'] != false;
    _shuffleO = d['shuffle_options'] == true;
    _calc = d['calculator'] != false;
    _showResult = d['show_result'] == true;
    _autoSubmit = d['auto_submit'] != false;
    _maxWarnings.text = '${(d['max_warnings'] as num?)?.toInt() ?? 3}';
    _lock = '${d['lock_mode'] ?? 'off'}';
  }

  Future<void> _load() async {
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'cbt/rules', query: {'exam_id': widget.examId});
      _fill(Map.from(d as Map));
    } catch (e) {
      _error = e is ApiException ? e.message : 'Could not load. Please try again.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'cbt/rules', body: {
        'exam_id': widget.examId,
        'min_minutes': int.tryParse(_minMinutes.text.trim()) ?? 0,
        'min_minutes_mode': _minPct ? 'percent' : 'fixed',
        'min_answered': int.tryParse(_minAnswered.text.trim()) ?? 0,
        'min_answered_mode': _ansPct ? 'percent' : 'fixed',
        'shuffle_questions': _shuffleQ,
        'shuffle_options': _shuffleO,
        'calculator': _calc,
        'show_result': _showResult,
        'max_warnings': (int.tryParse(_maxWarnings.text.trim()) ?? 3).clamp(1, 20).toInt(),
        'auto_submit': _autoSubmit,
        'lock_mode': _lock,
      });
      _fill(Map.from(d as Map));
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Exam rules saved.')));
      }
      return;
    } catch (e) {
      _error = e is ApiException ? e.message : 'Could not save. Please try again.';
    }
    if (mounted) setState(() => _saving = false);
  }

  /// One minimum: a number plus a choice between a fixed amount and a percent of the exam.
  Widget _minField(String label, TextEditingController c, bool pct, String fixedLabel, void Function(bool) onMode, int total, String unit) {
    final n = int.tryParse(c.text.trim()) ?? 0;
    String help = '0 = no minimum. This exam is $total $unit${unit == 'minutes' ? ' long' : ''}.';
    if (pct && n > 0 && total > 0) help = '${n.clamp(0, 100)}% of $total $unit = ${((total * n.clamp(0, 100)) / 100).ceil()} $unit.';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: c,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 2),
      ),
      const SizedBox(height: 8),
      SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: [ButtonSegment(value: false, label: Text(fixedLabel)), const ButtonSegment(value: true, label: Text('Percent'))],
        selected: {pct},
        onSelectionChanged: (v) => onMode(v.first),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: _loading
            ? const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('Exam rules', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                Text(widget.title, style: t.bodySmall),
                const SizedBox(height: 16),
                _minField('Minimum time before Submit', _minMinutes, _minPct, 'Minutes', (v) => setState(() => _minPct = v), _duration, 'minutes'),
                const SizedBox(height: 14),
                _minField('Minimum questions answered before Submit', _minAnswered, _ansPct, 'Questions', (v) => setState(() => _ansPct = v), _questions, 'questions'),
                const SizedBox(height: 6),
                TextField(
                  controller: _maxWarnings,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Warnings allowed (1 to 20)', helperText: 'A warning is given each time a student leaves the exam screen.'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _autoSubmit,
                  onChanged: (v) => setState(() => _autoSubmit = v),
                  title: const Text('Submit automatically when warnings are used up'),
                  subtitle: const Text('When off, the student keeps getting warnings and you see the count in Monitor.'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _showResult,
                  onChanged: (v) => setState(() => _showResult = v),
                  title: const Text('Show result after finishing'),
                  subtitle: const Text('Students see their score when they submit. You can change this at any time.'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _shuffleQ,
                  onChanged: (v) => setState(() => _shuffleQ = v),
                  title: const Text('Shuffle question order'),
                  subtitle: const Text('Each student gets their own order inside each subject.'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _shuffleO,
                  onChanged: (v) => setState(() => _shuffleO = v),
                  title: const Text('Shuffle the options (A, B, C, D)'),
                  subtitle: const Text('Each student sees the options in their own order.'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _calc,
                  onChanged: (v) => setState(() => _calc = v),
                  title: const Text('Allow the calculator'),
                  subtitle: const Text('Students can open a calculator during the exam.'),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: _lock,
                  decoration: const InputDecoration(labelText: 'Exam screen lock (all exams in this school)'),
                  items: const [
                    DropdownMenuItem(value: 'off', child: Text('Off (warnings only)')),
                    DropdownMenuItem(value: 'pin', child: Text('Screen pinning (any phone or tablet)')),
                    DropdownMenuItem(value: 'full', child: Text('Full lock (school tablets set up for it)')),
                  ],
                  onChanged: (v) => setState(() => _lock = v ?? 'off'),
                ),
                const SizedBox(height: 8),
                Text('Time up and too many warnings always submit the exam, whatever the minimums are.', style: t.bodySmall),
                if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save rules')),
                ),
              ]),
      ),
    );
  }
}
