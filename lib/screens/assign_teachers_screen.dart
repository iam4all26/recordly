import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart';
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

  Future<bool> _confirm(String title, String body) =>
      rkConfirm(context, title: title, text: body, action: 'Remove', icon: Icons.person_remove_outlined, danger: true);

  Future<void> _assign() async {
    final done = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AssignSheet(teachers: _teachers, free: _free, sid: _sid!, tid: _tid!),
    );
    if (done == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final missing = _free.fold<int>(0, (a, c) => a + ((c['subjects'] as List).length));
    return Scaffold(
      floatingActionButton: _loading || _tid == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _assign,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Assign subjects', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
      body: Column(children: [
        const RkHeader('Assign teachers', subtitle: 'Who teaches which subject each term'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: PickCard<int>(
                    label: 'Session',
                    icon: Icons.calendar_month_outlined,
                    value: _sid,
                    items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
                    onChanged: (v) {
                      _sid = v;
                      _tid = null;
                      _load();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PickCard<int>(
                    label: 'Term',
                    icon: Icons.layers_outlined,
                    value: _tid,
                    items: [for (final s in _terms) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
                    onChanged: (v) {
                      _tid = v;
                      _load();
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              const RkInfo("Assigning a teacher also updates this term's timetable."),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _error == null) ...[
                Row(children: [
                  _count(Icons.person_pin_outlined, '${_assigned.length}', 'Teachers busy', cs.primary),
                  const SizedBox(width: 10),
                  _count(Icons.person_off_outlined, '${_idle.length}', 'No subjects', Colors.orange.shade700),
                  const SizedBox(width: 10),
                  _count(Icons.help_outline, '$missing', 'No teacher', missing > 0 ? Colors.red.shade600 : Colors.green.shade600),
                ]),
                const SizedBox(height: 14),
                if (_idle.isNotEmpty)
                  RkCard(
                    accent: Colors.orange.shade600,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Teachers with no subjects this term (${_idle.length})', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text(_idle.map((e) => '${e['name']}').join(', '), style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ]),
                  ),
                if (_assigned.isEmpty) const RkEmpty('No assignments for this term yet.', icon: Icons.person_pin_outlined),
                for (var n = 0; n < _assigned.length; n++) _teacherCard(_assigned[n], n, t, cs),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _count(IconData icon, String value, String label, Color c) {
    final t = Theme.of(context).textTheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(height: 4),
          Text(value, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: c)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: t.labelSmall)),
        ]),
      ),
    );
  }

  Widget _teacherCard(Map<String, dynamic> a, int n, TextTheme t, ColorScheme cs) {
    return RkCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          PersonAvatar(name: '${a['name']}', radius: 22, staffId: int.tryParse('${a['teacher_id']}')),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${a['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
              RkFact(Icons.menu_book_outlined, '${a['total']} subject(s)'),
            ]),
          ),
          PopupMenuButton<String>(
            shape: rkMenuShape(),
            onSelected: (_) async {
              if (await _confirm('Remove all?', 'Remove all of ${a['name']}\'s subjects for this term?')) _remove(_i(a['teacher_id']));
            },
            itemBuilder: (_) => [rkMenuItem(context, 'all', Icons.delete_outline, 'Remove all subjects', danger: true)],
          ),
        ]),
        for (final c in _maps(a['classes'])) ...[
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.class_outlined, size: 16, color: cs.primary),
            const SizedBox(width: 6),
            Text('${c['class']}', style: t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Wrap(spacing: 6, runSpacing: 4, children: [
              for (final s in _maps(c['subjects']))
                InputChip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: cs.primary.withValues(alpha: 0.08),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  label: Text('${s['name']}'),
                  onDeleted: () async {
                    if (await _confirm('Unassign subject?', 'Remove ${s['name']} (${c['class']}) from ${a['name']}?')) {
                      _remove(_i(a['teacher_id']), subjectId: _i(s['id']));
                    }
                  },
                ),
            ]),
          ),
        ],
      ]),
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
    final cs = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (_, scroll) => Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 12 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const RkSheetTop(Icons.person_add_alt, 'Assign subjects', subtitle: 'Pick a teacher, then the subjects'),
          PickCard<int>(
            label: 'Teacher',
            icon: Icons.person_outline,
            hint: 'Choose a teacher',
            value: _teacher,
            items: [for (final t in widget.teachers) DropdownMenuItem(value: _i(t['id']), child: Text('${t['name']}'))],
            onChanged: (v) => setState(() => _teacher = v),
          ),
          const SizedBox(height: 14),
          const RkSection('Subjects without a teacher this term'),
          Expanded(
            child: widget.free.isEmpty
                ? const Center(child: Text('Every subject already has a teacher.'))
                : ListView(controller: scroll, children: [
                    for (final c in widget.free)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                        ),
                        child: Theme(
                          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                            leading: const RkTile(Icons.class_outlined, size: 38),
                            title: Text('${c['class']}  (${(c['subjects'] as List).length})', style: const TextStyle(fontWeight: FontWeight.w800)),
                            children: [
                              for (final s in _maps(c['subjects']))
                                CheckboxListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                                  title: Text('${s['name']}'),
                                  value: _picked.contains(_i(s['id'])),
                                  onChanged: (v) => setState(() => v == true ? _picked.add(_i(s['id'])) : _picked.remove(_i(s['id']))),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ]),
          ),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8)],
          RkButton('Assign ${_picked.length} subject(s)', icon: Icons.check, busy: _busy, onPressed: _save),
        ]),
      ),
    );
  }
}
