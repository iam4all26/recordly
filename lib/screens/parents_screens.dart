import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Future<bool> _confirm(BuildContext context, String title, String body, String yes) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
      ],
    ),
  );
  return ok == true;
}

Widget _busyChild(bool busy, String label) =>
    busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(label);

// ------------------------------------------------------------------ Parents

class ParentsScreen extends ConsumerStatefulWidget {
  const ParentsScreen({super.key});

  @override
  ConsumerState<ParentsScreen> createState() => _ParentsScreenState();
}

class _ParentsScreenState extends ConsumerState<ParentsScreen> {
  List<Map<String, dynamic>> _parents = [], _classes = [];
  int _total = 0;
  bool _loading = true;
  String? _error;
  final _search = TextEditingController();

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parents', query: {'q': _search.text.trim()}) as Map);
      _parents = _maps(d['parents']);
      _classes = _maps(d['classes']);
      _total = _i(d['total']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      if (mounted) _say(context, '${d['message'] ?? 'Done.'}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
  }

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ParentForm(parent: p),
    );
    if (done == true) _load();
  }

  Future<void> _link(Map<String, dynamic> p) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LinkSheet(parentId: _i(p['id']), classes: _classes),
    );
    if (done == true) _load();
  }

  Future<void> _bulk() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _BulkSheet(),
    );
    if (done == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Parents'), actions: [
        IconButton(tooltip: 'Add many', onPressed: _bulk, icon: const Icon(Icons.playlist_add)),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.person_add), label: const Text('Add parent')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              labelText: 'Search name, email or phone',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _load),
            ),
          ),
          const SizedBox(height: 8),
          Text('$_total parent account(s)', style: t.bodySmall),
          const SizedBox(height: 8),
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _parents.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No parents found.'))),
          for (final p in _parents)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${p['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                        Text('${p['phone']}', style: t.bodySmall),
                        if ('${p['email'] ?? ''}'.isNotEmpty) Text('${p['email']}', style: t.bodySmall),
                      ]),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'edit') _edit(p);
                        if (v == 'link') _link(p);
                        if (v == 'delete' && await _confirm(context, 'Delete parent?', 'Delete ${p['name']}, their student links and messages? This cannot be undone.', 'Delete')) {
                          _post('parents/delete', {'id': _i(p['id'])});
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit or reset password')),
                        PopupMenuItem(value: 'link', child: Text('Link students')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ]),
                  const SizedBox(height: 6),
                  if (_maps(p['students']).isEmpty)
                    Text('No students linked yet.', style: t.bodySmall)
                  else
                    Wrap(spacing: 6, runSpacing: 0, children: [
                      for (final s in _maps(p['students']))
                        InputChip(
                          visualDensity: VisualDensity.compact,
                          label: Text('${s['name']} (${s['class'] ?? '-'})${s['relationship'] != null && '${s['relationship']}'.isNotEmpty ? ' - ${s['relationship']}' : ''}${s['is_primary'] == true ? ' *' : ''}'),
                          onDeleted: () async {
                            if (await _confirm(context, 'Remove link?', 'Unlink ${s['name']} from ${p['name']}?', 'Remove')) {
                              _post('parents/unlink', {'parent_id': _i(p['id']), 'student_id': _i(s['student_id'])});
                            }
                          },
                        ),
                    ]),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ParentForm extends ConsumerStatefulWidget {
  final Map<String, dynamic>? parent;
  const _ParentForm({this.parent});

  @override
  ConsumerState<_ParentForm> createState() => _ParentFormState();
}

class _ParentFormState extends ConsumerState<_ParentForm> {
  late final _name = TextEditingController(text: '${widget.parent?['name'] ?? ''}');
  late final _phone = TextEditingController(text: '${widget.parent?['phone'] ?? ''}');
  late final _email = TextEditingController(text: '${widget.parent?['email'] ?? ''}');
  late final _address = TextEditingController(text: '${widget.parent?['address'] ?? ''}');
  final _pass = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'parents/save', body: {
        if (widget.parent != null) 'id': _i(widget.parent!['id']),
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'email': _email.text.trim(),
        'address': _address.text.trim(),
        'password': _pass.text.trim(),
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
    final edit = widget.parent != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(edit ? 'Edit parent' : 'Add parent', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 10),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone number')),
          const SizedBox(height: 10),
          TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (optional)')),
          const SizedBox(height: 10),
          TextField(controller: _address, decoration: const InputDecoration(labelText: 'Address (optional)')),
          const SizedBox(height: 10),
          TextField(
            controller: _pass,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: InputDecoration(labelText: edit ? 'New password (6 digits, leave empty to keep)' : 'Password (6 digits)'),
          ),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8)],
          FilledButton(onPressed: _busy ? null : _save, child: _busyChild(_busy, 'Save')),
        ]),
      ),
    );
  }
}

class _LinkSheet extends ConsumerStatefulWidget {
  final int parentId;
  final List<Map<String, dynamic>> classes;
  const _LinkSheet({required this.parentId, required this.classes});

  @override
  ConsumerState<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends ConsumerState<_LinkSheet> {
  List<Map<String, dynamic>> _students = [];
  final Set<int> _picked = {};
  int? _classId;
  final _rel = TextEditingController(text: 'Parent');
  bool _primary = false, _busy = false, _loadingStudents = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void dispose() {
    _rel.dispose();
    super.dispose();
  }

  Future<void> _loadStudents(int classId) async {
    setState(() {
      _loadingStudents = true;
      _students = [];
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'prefects/students', query: {'class_id': classId}) as Map);
      _students = _maps(d['students']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load students.';
    }
    if (mounted) setState(() => _loadingStudents = false);
  }

  Future<void> _save() async {
    if (_picked.isEmpty) {
      setState(() => _error = 'Tick at least one student.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _ctrl.authed('POST', 'parents/link', body: {
        'parent_id': widget.parentId,
        'student_ids': _picked.toList(),
        'relationship': _rel.text.trim(),
        'is_primary': _primary,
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
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Link students', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          PickField<int>(
            value: _classId,
            decoration: const InputDecoration(labelText: 'Class'),
            items: [for (final c in widget.classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
            onChanged: (v) {
              setState(() => _classId = v);
              if (v != null) _loadStudents(v);
            },
          ),
          if (_loadingStudents) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
          if (!_loadingStudents && _classId != null && _students.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No students in this class.')),
          for (final s in _students)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${s['name']}'),
              value: _picked.contains(_i(s['id'])),
              onChanged: (v) => setState(() => v == true ? _picked.add(_i(s['id'])) : _picked.remove(_i(s['id']))),
            ),
          const SizedBox(height: 8),
          TextField(controller: _rel, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Relationship', hintText: 'Father, Mother, Guardian')),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Primary contact for these students'), value: _primary, onChanged: (v) => setState(() => _primary = v)),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8)],
          FilledButton(onPressed: _busy ? null : _save, child: _busyChild(_busy, 'Link ${_picked.length} student(s)')),
        ]),
      ),
    );
  }
}

class _BulkSheet extends ConsumerStatefulWidget {
  const _BulkSheet();

  @override
  ConsumerState<_BulkSheet> createState() => _BulkSheetState();
}

class _BulkSheetState extends ConsumerState<_BulkSheet> {
  final _data = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'parents/bulk', body: {'data': _data.text}) as Map);
      _result = d;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final skipped = ((_result?['skipped']) as List?)?.map((e) => '$e').toList() ?? const <String>[];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Add many parents', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('One parent per line: Name, Phone. The default password is 123456 and an email is generated for each.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(controller: _data, minLines: 6, maxLines: 10, decoration: const InputDecoration(hintText: 'Musa Ibrahim, 08012345678\nAisha Bello, 08098765432')),
          if (_error != null) ...[const SizedBox(height: 8), ErrorBox(_error!)],
          if (_result != null) ...[
            const SizedBox(height: 8),
            Text('${_result!['message']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final s in skipped) Text('Skipped: $s', style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: 12),
          if (_result == null)
            FilledButton(onPressed: _busy ? null : _save, child: _busyChild(_busy, 'Create parents'))
          else
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Done')),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Student logins

class StudentLoginsScreen extends ConsumerStatefulWidget {
  const StudentLoginsScreen({super.key});

  @override
  ConsumerState<StudentLoginsScreen> createState() => _StudentLoginsScreenState();
}

class _StudentLoginsScreenState extends ConsumerState<StudentLoginsScreen> {
  List<Map<String, dynamic>> _sessions = [], _classes = [], _students = [];
  int? _sid, _cid, _currentSid;
  bool _loading = true;
  String? _error;
  final _search = TextEditingController();

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'student-logins', query: {
        if (_sid != null) 'session_id': _sid,
        if (_cid != null) 'class_id': _cid,
        'q': _search.text.trim(),
      }) as Map);
      _sessions = _maps(d['sessions']);
      _classes = _maps(d['classes']);
      _students = _maps(d['students']);
      _sid = _i(d['session_id']);
      _currentSid = _i(d['current_session_id']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _edit(Map<String, dynamic> s) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LoginForm(student: s, classes: _classes),
    );
    if (done == true) _load();
  }

  Future<void> _deactivate(Map<String, dynamic> s) async {
    if (!await _confirm(context, 'Mark inactive?', '${s['name']} will be marked inactive and removed from this list.', 'Mark inactive')) return;
    try {
      await _ctrl.authed('POST', 'student-logins/deactivate', body: {'id': _i(s['id'])});
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Student logins')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          PickField<int>(
            value: _sid,
            decoration: const InputDecoration(labelText: 'Session'),
            items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}${_i(s['id']) == _currentSid ? ' (current)' : ''}'))],
            onChanged: (v) {
              _sid = v;
              _load();
            },
          ),
          const SizedBox(height: 10),
          PickField<int>(
            value: _cid,
            decoration: const InputDecoration(labelText: 'Class'),
            items: [
              const DropdownMenuItem(value: 0, child: Text('All classes')),
              for (final c in _classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}')),
            ],
            onChanged: (v) {
              _cid = (v == null || v == 0) ? null : v;
              _load();
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(labelText: 'Search name or reg number', prefixIcon: const Icon(Icons.search), suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _load)),
          ),
          const SizedBox(height: 8),
          Text('${_students.length} student(s). To add a new student use Admit a student.', style: t.bodySmall),
          const SizedBox(height: 8),
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _students.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No students found.'))),
          for (final s in _students)
            Card(
              child: ListTile(
                title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${s['reg_number'] ?? ''}  ·  ${s['class'] ?? 'No class'}'),
                onTap: () => _edit(s),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) => v == 'edit' ? _edit(s) : _deactivate(s),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit or reset password')),
                    PopupMenuItem(value: 'off', child: Text('Mark inactive')),
                  ],
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _LoginForm extends ConsumerStatefulWidget {
  final Map<String, dynamic> student;
  final List<Map<String, dynamic>> classes;
  const _LoginForm({required this.student, required this.classes});

  @override
  ConsumerState<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends ConsumerState<_LoginForm> {
  late final _name = TextEditingController(text: '${widget.student['name']}');
  final _pass = TextEditingController();
  late int? _classId = widget.student['class_id'] == null ? null : _i(widget.student['class_id']);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_classId == null) {
      setState(() => _error = 'Choose a class.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'student-logins/save', body: {
        'id': _i(widget.student['id']),
        'name': _name.text.trim(),
        'class_id': _classId,
        'password': _pass.text.trim(),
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
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Student login', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text('${widget.student['reg_number'] ?? ''}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 10),
          PickField<int>(
            value: _classId,
            decoration: const InputDecoration(labelText: 'Class (current session)'),
            items: [for (final c in widget.classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
            onChanged: (v) => setState(() => _classId = v),
          ),
          const SizedBox(height: 10),
          TextField(controller: _pass, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'New password (6 digits, leave empty to keep)')),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8)],
          FilledButton(onPressed: _busy ? null : _save, child: _busyChild(_busy, 'Save')),
        ]),
      ),
    );
  }
}
