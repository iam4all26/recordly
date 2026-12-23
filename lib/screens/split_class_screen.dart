import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Split a class: pick the students to move, then either create a new class B for them or move them into an existing class.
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
  bool _createNew = true;
  bool _copyAssign = true;
  late final TextEditingController _nameA;
  late final TextEditingController _nameB;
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

  @override
  void initState() {
    super.initState();
    final base = _fromName == 'this class' ? '' : _fromName;
    _nameA = TextEditingController(text: _endsAbc ? base : '$base A');
    _nameB = TextEditingController(text: _endsAbc ? '' : '$base B');
  }

  @override
  void dispose() {
    _nameA.dispose();
    _nameB.dispose();
    super.dispose();
  }

  /// A name such as "JSS 1 A" or "Basic 3 B" already looks like a split class, so the admin types the names.
  bool get _endsAbc => RegExp(r'(^|\s)[A-Ca-c]$').hasMatch(_fromName.trim());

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
    final na = _nameA.text.trim(), nb = _nameB.text.trim();
    if (_createNew) {
      if (na.isEmpty || nb.isEmpty) {
        setState(() => _error = 'Enter both class names.');
        return;
      }
      if (na.toLowerCase() == nb.toLowerCase()) {
        setState(() => _error = 'The two classes need different names.');
        return;
      }
    } else if (_toClassId == null) {
      setState(() => _error = 'Choose the class to move them into.');
      return;
    }
    final n = _picked.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_createNew ? 'Split class' : 'Move students'),
        content: Text(_createNew
            ? 'Rename $_fromName to "$na", create the new class "$nb" and move $n student${n == 1 ? '' : 's'} into it?\n\nOnly the class changes. Scores, attendance, fees and other records stay as they are.'
            : 'Move $n student${n == 1 ? '' : 's'} from $_fromName to $_toName?\n\nOnly the class changes. Scores, attendance, fees and other records stay as they are.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(_createNew ? 'Split' : 'Move')),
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
        if (_createNew) ...{
          'create_new_class': true,
          'name_a': na,
          'name_b': nb,
          'copy_assignments': _copyAssign,
        } else
          'to_class_id': _toClassId,
        'student_ids': _picked.toList(),
      });
      final msg = (d is Map ? d['message'] : null)?.toString() ?? (_createNew ? 'Class split.' : 'Students moved.');
      if (!mounted) return;
      Navigator.of(context).pop(msg);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not move the students. Check your connection and try again.');
    }
    if (mounted) setState(() => _busy = false);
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

  Widget _header() {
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
                Text('Split $_fromName', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                const Text('Move students into a new or existing class', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Icon(Icons.call_split, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            const SizedBox(width: 8),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final others = widget.classes.where((c) => (c['id'] as num).toInt() != widget.fromClassId).toList();
    return Scaffold(
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            onPressed: _busy ? null : _move,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.call_split),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_createNew
                  ? (_picked.isEmpty ? 'Split class' : 'Split and move ${_picked.length} student${_picked.length == 1 ? '' : 's'}')
                  : (_picked.isEmpty ? 'Move students' : 'Move ${_picked.length} student${_picked.length == 1 ? '' : 's'}')),
            ),
          ),
        ),
      ),
      body: Column(children: [
        _header(),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 16), children: [
            if (_error != null) ErrorBox(_error!),
            _card([
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('New class B')),
                    ButtonSegment(value: false, label: Text('Existing class')),
                  ],
                  selected: {_createNew},
                  onSelectionChanged: _busy
                      ? null
                      : (v) => setState(() {
                            _createNew = v.first;
                            _error = null;
                          }),
                ),
              ),
              const SizedBox(height: 14),
              if (_createNew) ...[
                Text(
                  _endsAbc
                      ? 'The name "$_fromName" already ends in A, B or C. Type the names you want for this class and the new class.'
                      : '$_fromName will become ${_nameA.text.trim().isEmpty ? '...' : _nameA.text.trim()}. A new class ${_nameB.text.trim().isEmpty ? '...' : _nameB.text.trim()} will be created with the same section and settings.',
                  style: tt.bodyMedium,
                ),
                const SizedBox(height: 12),
                TextField(controller: _nameA, enabled: !_busy, maxLength: 50, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'This class becomes', counterText: '')),
                const SizedBox(height: 12),
                TextField(controller: _nameB, enabled: !_busy, maxLength: 50, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'New class', counterText: '')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _copyAssign,
                  onChanged: _busy ? null : (v) => setState(() => _copyAssign = v),
                  title: const Text('Copy subject teachers', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Recommended. Scores only show on a class sheet for subjects that have a teacher.'),
                ),
                Text('The new class gets the same subjects, and the students move with all their scores. The class teacher and the timetable are not copied: assign a class teacher and generate its timetable afterwards.',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ] else
                PickField<int>(
                  value: _toClassId,
                  decoration: const InputDecoration(labelText: 'Move the selected students into'),
                  items: others.map((c) => DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))).toList(),
                  onChanged: (v) => setState(() {
                    _toClassId = v;
                    _error = null;
                  }),
                ),
            ]),
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline, size: 20, color: cs.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Only the class changes. Scores, attendance, fees and parents stay exactly as they are, and past sessions are not touched.',
                      style: tt.bodySmall?.copyWith(color: cs.onSurface)),
                ),
              ]),
            ),
            Row(children: [
              Expanded(child: Text('${_picked.length} of ${widget.students.length} selected', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
              TextButton(onPressed: () => _toggleAll(!_allPicked), child: Text(_allPicked ? 'Clear all' : 'Select all')),
            ]),
            const SizedBox(height: 4),
            for (final s in widget.students)
              Builder(builder: (context) {
                final id = (s['id'] as num).toInt();
                final on = _picked.contains(id);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: on ? cs.primary.withValues(alpha: 0.08) : cs.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: on ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6), width: on ? 1.5 : 1),
                  ),
                  child: CheckboxListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    value: on,
                    onChanged: _busy
                        ? null
                        : (v) => setState(() {
                              if (v == true) {
                                _picked.add(id);
                              } else {
                                _picked.remove(id);
                              }
                              _error = null;
                            }),
                    title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: ('${s['reg_number'] ?? ''}').isEmpty ? null : Text('${s['reg_number']}'),
                    controlAffinity: ListTileControlAffinity.trailing,
                    secondary: PersonAvatar(photoUrl: s['photo_url'] as String?, name: '${s['name']}', radius: 20),
                  ),
                );
              }),
          ]),
        ),
      ]),
    );
  }
}
