import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Split a class: pick the students to move and the class to move them into.
/// Only the class changes. Scores, attendance, fees and every other record stay as they are.
class SplitClassScreen extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> classes;
  final int fromClassId;
  final List<Map<String, dynamic>> students;
  const SplitClassScreen({super.key, required this.classes, required this.fromClassId, required this.students});

  @override
  ConsumerState<SplitClassScreen> createState() => _SplitClassScreenState();
}

class _SplitClassScreenState extends ConsumerState<SplitClassScreen> {
  final Set<int> _picked = {};
  int? _toClassId;
  bool _busy = false;
  String? _error;

  String get _fromName {
    for (final c in widget.classes) {
      if ((c['id'] as num).toInt() == widget.fromClassId) return '${c['name']}';
    }
    return 'this class';
  }

  String get _toName {
    for (final c in widget.classes) {
      if ((c['id'] as num).toInt() == _toClassId) return '${c['name']}';
    }
    return '';
  }

  bool get _allPicked => widget.students.isNotEmpty && _picked.length == widget.students.length;

  void _toggleAll(bool on) => setState(() {
        _picked.clear();
        if (on) _picked.addAll(widget.students.map((s) => (s['id'] as num).toInt()));
      });

  Future<void> _move() async {
    if (_picked.isEmpty) {
      setState(() => _error = 'Select at least one student to move.');
      return;
    }
    if (_toClassId == null) {
      setState(() => _error = 'Choose the class to move them into.');
      return;
    }
    final n = _picked.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Move students'),
        content: Text('Move $n student${n == 1 ? '' : 's'} from $_fromName to $_toName?\n\nOnly the class changes. Scores, attendance, fees and other records stay as they are.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Move')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'students/split', body: {
        'from_class_id': widget.fromClassId,
        'to_class_id': _toClassId,
        'student_ids': _picked.toList(),
      });
      final msg = (d is Map ? d['message'] : null)?.toString() ?? 'Students moved.';
      if (!mounted) return;
      Navigator.of(context).pop(msg);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not move the students. Check your connection and try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final others = widget.classes.where((c) => (c['id'] as num).toInt() != widget.fromClassId).toList();
    return Scaffold(
      appBar: AppBar(title: Text('Split $_fromName')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _busy ? null : _move,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.call_split),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_picked.isEmpty ? 'Move students' : 'Move ${_picked.length} student${_picked.length == 1 ? '' : 's'}'),
            ),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), children: [
        if (_error != null) ErrorBox(_error!),
        PickField<int>(
          value: _toClassId,
          decoration: const InputDecoration(labelText: 'Move the selected students into'),
          items: others.map((c) => DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))).toList(),
          onChanged: (v) => setState(() {
            _toClassId = v;
            _error = null;
          }),
        ),
        const SizedBox(height: 8),
        Text('Only the class changes. Scores, attendance, fees and parents stay exactly as they are, and past sessions are not touched.',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Text('${_picked.length} of ${widget.students.length} selected', style: tt.titleSmall)),
          TextButton(onPressed: () => _toggleAll(!_allPicked), child: Text(_allPicked ? 'Clear all' : 'Select all')),
        ]),
        const SizedBox(height: 4),
        for (final s in widget.students)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              margin: EdgeInsets.zero,
              child: CheckboxListTile(
                value: _picked.contains((s['id'] as num).toInt()),
                onChanged: _busy
                    ? null
                    : (v) => setState(() {
                          final id = (s['id'] as num).toInt();
                          if (v == true) {
                            _picked.add(id);
                          } else {
                            _picked.remove(id);
                          }
                          _error = null;
                        }),
                title: Text('${s['name']}'),
                subtitle: ('${s['reg_number'] ?? ''}').isEmpty ? null : Text('${s['reg_number']}'),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ),
          ),
      ]),
    );
  }
}
