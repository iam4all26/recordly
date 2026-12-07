import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

/// Which teacher teaches which subject, per session and term. Admin only.
class AssignTeachersScreen extends ConsumerStatefulWidget {
  const AssignTeachersScreen({super.key});

  @override
  ConsumerState<AssignTeachersScreen> createState() => _AssignTeachersScreenState();
}

class _AssignTeachersScreenState extends ConsumerState<AssignTeachersScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _teachers = [], _assigned = [], _free = [], _idle = [];
  int? _sid, _tid;
  bool _loading = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'teacher-assignments', query: {
        if (_sid != null) 'session_id': _sid,
        if (_tid != null) 'term_id': _tid,
      }) as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _teachers = _maps(d['teachers']);
      _assigned = _maps(d['assigned']);
      _free = _maps(d['free_subjects']);
      _idle = _maps(d['unassigned_teachers']);
      _sid = _i(d['session_id']);
      _tid = _i(d['term_id']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _remove(int teacherId, {int? subjectId}) async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'teacher-assignments/remove', body: {
        'teacher_id': teacherId,
        if (subjectId != null) 'subject_id': subjectId,
        'session_id': _sid,
        'term_id': _tid,
      }) as Map);
      _say('${d['message']}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Could not remove. Check your connection.');
    }
  }

  Future<bool> _confirm(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _assign() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AssignSheet(teachers: _teachers, free: _free, sid: _sid!, tid: _tid!),
    );
    if (done == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Assign teachers')),
      floatingActionButton: _loading || _tid == null ? null : FloatingActionButton.extended(onPressed: _assign, icon: const Icon(Icons.person_add_alt), label: const Text('Assign subjects')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          PickField<int>(
            value: _sid,
            decoration: const InputDecoration(labelText: 'Session'),
            items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
            onChanged: (v) {
              _sid = v;
              _tid = null;
              _load();
            },
          ),
          const SizedBox(height: 10),
          PickField<int>(
            value: _tid,
            decoration: const InputDecoration(labelText: 'Term'),
            items: [for (final s in _terms) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
            onChanged: (v) {
              _tid = v;
              _load();
            },
          ),
          const SizedBox(height: 8),
          Text('Assigning a teacher also updates this term\'s timetable.', style: t.bodySmall),
          const SizedBox(height: 8),
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _error == null) ...[
            if (_idle.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Teachers with no subjects this term (${_idle.length})', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(_idle.map((e) => '${e['name']}').join(', '), style: t.bodySmall),
                  ]),
                ),
              ),
            if (_free.isNotEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('${_free.fold<int>(0, (a, c) => a + ((c['subjects'] as List).length))} subject(s) still have no teacher.', style: t.bodySmall)),
            if (_assigned.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No assignments for this term yet.'))),
            for (final a in _assigned)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${a['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          Text('${a['total']} subject(s)', style: t.bodySmall),
                        ]),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (_) async {
                          if (await _confirm('Remove all?', 'Remove all of ${a['name']}\'s subjects for this term?')) _remove(_i(a['teacher_id']));
                        },
                        itemBuilder: (_) => const [PopupMenuItem(value: 'all', child: Text('Remove all subjects'))],
                      ),
                    ]),
                    for (final c in _maps(a['classes'])) ...[
                      const SizedBox(height: 8),
                      Text('${c['class']}', style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                      Wrap(spacing: 6, runSpacing: 0, children: [
                        for (final s in _maps(c['subjects']))
                          InputChip(
                            visualDensity: VisualDensity.compact,
                            label: Text('${s['name']}'),
                            onDeleted: () async {
                              if (await _confirm('Unassign subject?', 'Remove ${s['name']} (${c['class']}) from ${a['name']}?')) _remove(_i(a['teacher_id']), subjectId: _i(s['id']));
                            },
                          ),
                      ]),
                    ],
                  ]),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}

class _AssignSheet extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> teachers, free;
  final int sid, tid;
  const _AssignSheet({required this.teachers, required this.free, required this.sid, required this.tid});

  @override
  ConsumerState<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends ConsumerState<_AssignSheet> {
  int? _teacher;
  final Set<int> _picked = {};
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_teacher == null || _picked.isEmpty) {
      setState(() => _error = 'Choose a teacher and at least one subject.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'teacher-assignments/assign', body: {
        'teacher_id': _teacher,
        'subject_ids': _picked.toList(),
        'session_id': widget.sid,
        'term_id': widget.tid,
      });
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, scroll) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 12 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Assign subjects', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          PickField<int>(
            value: _teacher,
            decoration: const InputDecoration(labelText: 'Teacher'),
            items: [for (final t in widget.teachers) DropdownMenuItem(value: _i(t['id']), child: Text('${t['name']}'))],
            onChanged: (v) => setState(() => _teacher = v),
          ),
          const SizedBox(height: 8),
          Text('Subjects without a teacher this term', style: Theme.of(context).textTheme.labelLarge),
          Expanded(
            child: widget.free.isEmpty
                ? const Center(child: Text('Every subject already has a teacher.'))
                : ListView(controller: scroll, children: [
                    for (final c in widget.free)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text('${c['class']}  (${(c['subjects'] as List).length})', style: const TextStyle(fontWeight: FontWeight.w700)),
                        children: [
                          for (final s in _maps(c['subjects']))
                            CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text('${s['name']}'),
                              value: _picked.contains(_i(s['id'])),
                              onChanged: (v) => setState(() => v == true ? _picked.add(_i(s['id'])) : _picked.remove(_i(s['id']))),
                            ),
                        ],
                      ),
                  ]),
          ),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8)],
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text('Assign ${_picked.length} subject(s)'),
          ),
        ]),
      ),
    );
  }
}
