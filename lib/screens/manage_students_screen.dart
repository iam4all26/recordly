import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'split_class_screen.dart';
import 'students_bulk_screen.dart';
import 'student_profile_screen.dart';
import 'students_records_screen.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Admin / ICT officer: browse students by class or search, edit details, add students, move to trash.
class ManageStudentsScreen extends ConsumerStatefulWidget {
  const ManageStudentsScreen({super.key});

  @override
  ConsumerState<ManageStudentsScreen> createState() => _ManageStudentsScreenState();
}

class _ManageStudentsScreenState extends ConsumerState<ManageStudentsScreen> {
  List<Map<String, dynamic>> _sessions = [], _classes = [], _students = [];
  int? _sessionId, _currentSessionId, _classId;
  final _search = TextEditingController();
  String _query = '';
  bool _booting = true, _loading = false, _limited = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('students/options') as Map);
      _sessions = _maps(d['sessions']);
      _classes = _maps(d['classes']);
      _currentSessionId = (d['current_session_id'] as num?)?.toInt();
      _sessionId = _currentSessionId ?? (_sessions.isEmpty ? null : (_sessions.first['id'] as num).toInt());
      if (_classes.isNotEmpty) _classId = (_classes.first['id'] as num).toInt();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (!mounted) return;
    setState(() => _booting = false);
    if (_error == null) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('students/list', query: {
        if (_sessionId != null) 'session_id': _sessionId,
        if (_query.isEmpty && _classId != null) 'class_id': _classId,
        if (_query.isNotEmpty) 'search': _query,
      }) as Map);
      _students = _maps(d['students']);
      _limited = d['limited'] == true;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _split() async {
    if (_classId == null) return;
    final msg = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => SplitClassScreen(classes: _classes, fromClassId: _classId!, students: _students),
    ));
    if (!mounted || msg == null) return;
    _snack(msg);
    // the split may have renamed this class and created a new one, so reload the class list too
    try {
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('students/options') as Map);
      _classes = _maps(d['classes']);
    } catch (_) {}
    if (!mounted) return;
    setState(() {});
    _load();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _open(Map<String, dynamic> s) async {
    final r = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => StudentProfileScreen(studentId: (s['id'] as num).toInt(), name: '${s['name']}'),
    ));
    if (!mounted) return;
    if (r == 'edit') {
      await _edit(s);
    } else if (r == 'changed') {
      _load();
    }
  }

  Future<void> _edit(Map<String, dynamic> s) async {
    final msg = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditSheet(student: s),
    );
    if (msg != null) {
      _snack(msg);
      _load();
    }
  }

  Future<void> _add() async {
    final msg = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddSheet(classes: _classes, initialClassId: _classId),
    );
    if (msg != null) {
      _snack(msg);
      _load();
    }
  }

  Future<void> _export() async {
    final all = _classId == null || _query.isNotEmpty;
    _snack('Preparing the file...');
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'students/export', query: {
        if (_sessionId != null) 'session_id': _sessionId,
        if (!all) 'class_id': _classId,
      }) as Map);
      final name = '${d['filename']}';
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: 'Save student list',
        fileName: name,
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        bytes: utf8.encode('${d['csv']}'),
      );
      if (saved != null) _snack('Saved ${d['count']} student(s).');
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('The file could not be saved.');
    }
  }

  Future<void> _bulk() async {
    final msg = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => StudentsBulkScreen(classes: _classes, initialClassId: _classId),
    ));
    if (msg != null) {
      _snack(msg);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final viewingOld = _sessionId != null && _sessionId != _currentSessionId;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Students'),
        actions: [
          if (!_booting)
            IconButton(
              tooltip: 'Export CSV',
              onPressed: _export,
              icon: const Icon(Icons.download_outlined),
            ),
          if (!_booting && _query.isEmpty && _sessionId == _currentSessionId && _classes.isNotEmpty && _students.isNotEmpty)
            IconButton(
              tooltip: 'Split class',
              onPressed: _split,
              icon: const Icon(Icons.call_split),
            ),
          if (!_booting)
            IconButton(
              tooltip: 'Bulk upload',
              onPressed: _bulk,
              icon: const Icon(Icons.upload_file),
            ),
          if (!_booting)
            IconButton(
              tooltip: 'Graduate and exit',
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StudentsRecordsScreen()));
                if (mounted) _load();
              },
              icon: const Icon(Icons.school_outlined),
            ),
        ],
      ),
      floatingActionButton: _booting
          ? null
          : FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.person_add), label: const Text('Add students')),
      body: _booting
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search name, phone, address or reg. number',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _search.clear();
                              _query = '';
                              _load();
                            }),
                  ),
                  onSubmitted: (v) {
                    _query = v.trim();
                    _load();
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(children: [
                  Expanded(
                    child: PickField<int>(
                      isExpanded: true,
                      value: _sessionId,
                      decoration: const InputDecoration(labelText: 'Session'),
                      items: _sessions.map((s) => DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))).toList(),
                      onChanged: (v) {
                        _sessionId = v;
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PickField<int>(
                      isExpanded: true,
                      value: _query.isEmpty ? _classId : null,
                      decoration: InputDecoration(labelText: 'Class', enabled: _query.isEmpty),
                      items: _classes.map((c) => DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))).toList(),
                      onChanged: _query.isEmpty
                          ? (v) {
                              _classId = v;
                              _load();
                            }
                          : null,
                    ),
                  ),
                ]),
              ),
              if (viewingOld)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text('You are looking at an earlier session. New students are always added to the current one.',
                      style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ),
              if (_error != null) Padding(padding: const EdgeInsets.all(12), child: ErrorBox(_error!)),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: _students.isEmpty
                            ? ListView(children: const [Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No students found.')))])
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                                itemCount: _students.length + 1,
                                itemBuilder: (c, i) {
                                  if (i == 0) {
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 6, left: 4),
                                      child: Text('${_students.length} student(s)${_limited ? ' (showing the first 400)' : ''}',
                                          style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                    );
                                  }
                                  final s = _students[i - 1];
                                  final scholarship = s['student_type'] == 'scholarship';
                                  return Card(
                                    child: ListTile(
                                      title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                      subtitle: Text([
                                        if ((s['reg_number'] ?? '').toString().isNotEmpty) '${s['reg_number']}',
                                        if (_query.isNotEmpty) '${s['class_name']}',
                                        if ((s['gender'] ?? '').toString().isNotEmpty) '${s['gender']}',
                                        if (scholarship) 'Scholarship',
                                      ].join('  |  ')),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => _open(s),
                                    ),
                                  );
                                },
                              ),
                      ),
              ),
            ]),
    );
  }
}

class _EditSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> student;
  const _EditSheet({required this.student});

  @override
  ConsumerState<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends ConsumerState<_EditSheet> {
  late final _name = TextEditingController(text: '${widget.student['name']}');
  late final _address = TextEditingController(text: '${widget.student['address']}');
  late final _contact = TextEditingController(text: '${widget.student['contact']}');
  late final _dob = TextEditingController(text: '${widget.student['dob']}');
  late String _gender = '${widget.student['gender']}';
  late String _type = '${widget.student['student_type']}';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _address, _contact, _dob]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'The student name is required.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'students/update', body: {
        'id': widget.student['id'],
        'name': _name.text.trim(),
        'address': _address.text.trim(),
        'contact': _contact.text.trim(),
        'dob': _dob.text.trim(),
        'gender': _gender,
        'student_type': _type,
      });
      if (mounted) Navigator.pop(context, (d is Map ? d['message'] : null)?.toString() ?? 'Saved.');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  Future<void> _trash() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Move to trash?'),
        content: Text('${widget.student['name']} will be hidden from lists. Nothing is erased.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Move to trash')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'students/trash', body: {'ids': [widget.student['id']]});
      if (mounted) Navigator.pop(context, (d is Map ? d['message'] : null)?.toString() ?? 'Done.');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Edit student', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          if ((widget.student['reg_number'] ?? '').toString().isNotEmpty) Text('${widget.student['reg_number']}  |  ${widget.student['class_name']}'),
          const SizedBox(height: 12),
          if (_error != null) ErrorBox(_error!),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name *')),
          const SizedBox(height: 12),
          PickField<String>(
            value: ['Male', 'Female'].contains(_gender) ? _gender : null,
            decoration: const InputDecoration(labelText: 'Gender'),
            items: const [DropdownMenuItem(value: 'Male', child: Text('Male')), DropdownMenuItem(value: 'Female', child: Text('Female'))],
            onChanged: (v) => _gender = v ?? '',
          ),
          const SizedBox(height: 12),
          TextField(controller: _dob, keyboardType: TextInputType.datetime, decoration: const InputDecoration(labelText: 'Date of birth (YYYY-MM-DD)')),
          const SizedBox(height: 12),
          TextField(controller: _contact, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Contact phone')),
          const SizedBox(height: 12),
          TextField(controller: _address, decoration: const InputDecoration(labelText: 'Address')),
          const SizedBox(height: 12),
          PickField<String>(
            value: _type == 'scholarship' ? 'scholarship' : 'regular',
            decoration: const InputDecoration(labelText: 'Student type'),
            items: const [DropdownMenuItem(value: 'regular', child: Text('Regular')), DropdownMenuItem(value: 'scholarship', child: Text('Scholarship'))],
            onChanged: (v) => _type = v ?? 'regular',
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save changes'),
            ),
          ),
          TextButton.icon(
            onPressed: _busy ? null : _trash,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Move to trash'),
          ),
        ]),
      ),
    );
  }
}

class _AddSheet extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> classes;
  final int? initialClassId;
  const _AddSheet({required this.classes, required this.initialClassId});

  @override
  ConsumerState<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends ConsumerState<_AddSheet> {
  final _text = TextEditingController();
  int? _classId;
  String _intake = 'existing';
  String _type = 'regular';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _classId = widget.initialClassId;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_classId == null || _text.text.trim().isEmpty) {
      setState(() => _error = 'Choose a class and enter at least one student.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'students/add', body: {
        'class_id': _classId,
        'intake_status': _intake,
        'student_type': _type,
        'students': _text.text,
      });
      if (mounted) Navigator.pop(context, (d is Map ? d['message'] : null)?.toString() ?? 'Added.');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Add students', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          if (_error != null) ErrorBox(_error!),
          PickField<int>(
            value: _classId,
            decoration: const InputDecoration(labelText: 'Class *'),
            items: widget.classes.map((c) => DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))).toList(),
            onChanged: (v) => _classId = v,
          ),
          const SizedBox(height: 12),
          PickField<String>(
            value: _intake,
            decoration: const InputDecoration(labelText: 'Intake'),
            items: const [
              DropdownMenuItem(value: 'existing', child: Text('Existing / returning (no levies)')),
              DropdownMenuItem(value: 'new', child: Text('New admission (charge levies)')),
            ],
            onChanged: (v) => _intake = v ?? 'existing',
          ),
          const SizedBox(height: 12),
          PickField<String>(
            value: _type,
            decoration: const InputDecoration(labelText: 'Default student type'),
            items: const [DropdownMenuItem(value: 'regular', child: Text('Regular')), DropdownMenuItem(value: 'scholarship', child: Text('Scholarship'))],
            onChanged: (v) => _type = v ?? 'regular',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 5,
            maxLines: 10,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Students, one per line *',
              helperText: 'Name, address, phone, date of birth (2015-03-28), type. Only the name is required.',
              helperMaxLines: 3,
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Add students'),
            ),
          ),
        ]),
      ),
    );
  }
}
