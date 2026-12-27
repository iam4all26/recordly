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
  bool _shuffleQ = true;
  bool _shuffleO = false;
  bool _calc = true;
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
    super.dispose();
  }

  void _fill(Map d) {
    _duration = (d['duration'] as num?)?.toInt() ?? 0;
    _minMinutes.text = '${(d['min_minutes'] as num?)?.toInt() ?? 0}';
    _minAnswered.text = '${(d['min_answered'] as num?)?.toInt() ?? 0}';
    _shuffleQ = d['shuffle_questions'] != false;
    _shuffleO = d['shuffle_options'] == true;
    _calc = d['calculator'] != false;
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
        'min_answered': int.tryParse(_minAnswered.text.trim()) ?? 0,
        'shuffle_questions': _shuffleQ,
        'shuffle_options': _shuffleO,
        'calculator': _calc,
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
                TextField(
                  controller: _minMinutes,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'Minimum minutes before Submit', helperText: '0 = no minimum. The exam is $_duration minutes long.'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _minAnswered,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Minimum questions answered before Submit', helperText: '0 = no minimum.'),
                ),
                const SizedBox(height: 6),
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
