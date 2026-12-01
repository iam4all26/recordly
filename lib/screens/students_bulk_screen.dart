import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

const _template = 'Name,Address,Contact,DOB,Type,Gender\n'
    'Amina Yusuf,12 Kano Road,08031234567,2015-03-28,regular,Female\n'
    'Ibrahim Musa,5 Zaria Street,08098765432,2014-11-02,scholarship,Male\n';

/// Upload many students from a CSV file or pasted lines: check first, then save. Admin or ICT officer.
class StudentsBulkScreen extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> classes;
  final int? initialClassId;
  const StudentsBulkScreen({super.key, required this.classes, this.initialClassId});

  @override
  ConsumerState<StudentsBulkScreen> createState() => _StudentsBulkScreenState();
}

class _StudentsBulkScreenState extends ConsumerState<StudentsBulkScreen> {
  int _step = 0; // 0 choose, 1 review, 2 done
  int? _classId;
  String _intake = 'existing';
  String _type = 'regular';
  final _paste = TextEditingController();
  String? _fileName;
  String _fileText = '';
  bool _busy = false;
  String? _error;

  List<Map<String, dynamic>> _rows = [];
  final Set<int> _off = {}; // row indexes the admin switched off
  List<Map<String, dynamic>> _added = [];

  @override
  void initState() {
    super.initState();
    _classId = widget.initialClassId ?? (widget.classes.isNotEmpty ? (widget.classes.first['id'] as num).toInt() : null);
    _paste.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  String get _className {
    for (final c in widget.classes) {
      if ((c['id'] as num).toInt() == _classId) return c['name'].toString();
    }
    return '';
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'txt'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) {
      _snack('That file could not be read. Try another one.');
      return;
    }
    if (bytes.length > 1500 * 1024) {
      _snack('The file is too large. Split it into smaller files.');
      return;
    }
    String text;
    try {
      text = utf8.decode(bytes);
    } catch (_) {
      text = latin1.decode(bytes);
    }
    setState(() {
      _fileName = f.name;
      _fileText = text;
      _error = null;
    });
  }

  String get _source => _fileText.isNotEmpty ? _fileText : _paste.text;

  Future<void> _check() async {
    FocusScope.of(context).unfocus();
    if (_classId == null) {
      setState(() => _error = 'Choose a class.');
      return;
    }
    if (_source.trim().isEmpty) {
      setState(() => _error = 'Choose a CSV file or paste the students.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'students/bulk/preview',
          body: {'class_id': _classId, 'student_type': _type, 'text': _source});
      final m = Map<String, dynamic>.from(d as Map);
      final rows = ((m['rows'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _off
          ..clear()
          ..addAll(rows.where((r) => r['status'] == 'error').map((r) => (r['index'] as num).toInt()));
        _step = 1;
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  List<Map<String, dynamic>> get _selected =>
      _rows.where((r) => r['status'] != 'error' && !_off.contains((r['index'] as num).toInt())).toList();

  Future<void> _save() async {
    final sel = _selected;
    if (sel.isEmpty) {
      _snack('Nothing is selected.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save students?'),
        content: Text(
            '${sel.length} student(s) will be added to $_className.'
            '${_intake == 'new' ? '\nThey are new admissions, so this term\'s levies will be charged.' : ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'students/bulk/commit', body: {
        'class_id': _classId,
        'intake_status': _intake,
        'student_type': _type,
        'rows': [
          for (final r in sel)
            {
              'name': r['name'],
              'address': r['address'],
              'contact': r['contact'],
              'dob': r['dob'],
              'type': r['type'],
              'gender': r['gender'],
            }
        ],
      });
      final m = Map<String, dynamic>.from(d as Map);
      if (!mounted) return;
      setState(() {
        _added = ((m['added'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _step = 2;
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
      _snack(e.message);
    }
  }

  Future<bool> _confirmLeave() async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave without saving?'),
        content: const Text('The checked list will be lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
        ],
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step != 1,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(['Bulk upload', 'Check students', 'Upload complete'][_step]),
          leading: _step == 1
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _busy ? null : () => setState(() => _step = 0),
                )
              : null,
        ),
        body: [_chooseView, _reviewView, _doneView][_step](),
        bottomNavigationBar: _step == 2 ? null : _bottomBar(),
      ),
    );
  }

  Widget? _bottomBar() {
    if (_step == 0) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _busy ? null : _check,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('Check students'),
          ),
        ),
      );
    }
    final n = _selected.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton(
          onPressed: (_busy || n == 0) ? null : _save,
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Text('Save $n student${n == 1 ? '' : 's'}'),
        ),
      ),
    );
  }

  Widget _chooseView() {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        PickField<int>(
          value: _classId,
          decoration: const InputDecoration(labelText: 'Class'),
          items: [
            for (final c in widget.classes)
              DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text(c['name'].toString()))
          ],
          onChanged: (v) => setState(() => _classId = v),
        ),
        const SizedBox(height: 12),
        PickField<String>(
          value: _intake,
          decoration: const InputDecoration(labelText: 'Intake'),
          items: const [
            DropdownMenuItem(value: 'existing', child: Text('Existing students (no levies charged)')),
            DropdownMenuItem(value: 'new', child: Text('New admissions (charge this term\'s levies)')),
          ],
          onChanged: (v) => setState(() => _intake = v ?? _intake),
        ),
        const SizedBox(height: 12),
        PickField<String>(
          value: _type,
          decoration: const InputDecoration(labelText: 'Default student type'),
          items: const [
            DropdownMenuItem(value: 'regular', child: Text('Regular')),
            DropdownMenuItem(value: 'scholarship', child: Text('Scholarship')),
          ],
          onChanged: (v) => setState(() => _type = v ?? _type),
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Choose a CSV file', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Columns: Name, Address, Contact, DOB (YYYY-MM-DD), Type, Gender. Only Name is required. At most 500 students.',
                  style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(height: 12),
              Row(children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(140, 44)),
                  onPressed: _busy ? null : _pickFile,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Choose file'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_fileName ?? 'No file chosen',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
                ),
                if (_fileName != null)
                  IconButton(
                    onPressed: () => setState(() {
                      _fileName = null;
                      _fileText = '';
                    }),
                    icon: const Icon(Icons.close),
                  ),
              ]),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(const ClipboardData(text: _template));
                  _snack('Template copied. Paste it into a spreadsheet or text file and edit it.');
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy a template'),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Or paste the students', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('One student per line, separated by commas.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(height: 10),
              TextField(
                controller: _paste,
                enabled: _fileText.isEmpty,
                minLines: 4,
                maxLines: 8,
                decoration: InputDecoration(
                  hintText: 'Amina Yusuf, 12 Kano Road, 08031234567, 2015-03-28, regular',
                  helperText: _fileText.isEmpty ? null : 'A file is chosen. Remove it to paste instead.',
                ),
              ),
            ]),
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 12), ErrorBox(_error!)],
      ],
    );
  }

  Color _statusColor(String s) =>
      s == 'error' ? Colors.red.shade600 : (s == 'warning' ? Colors.orange.shade700 : Colors.green.shade600);

  Widget _chip(String label, int n, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
        child: Text('$n $label', style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
      );

  Widget _reviewView() {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final ok = _rows.where((r) => r['status'] == 'ok').length;
    final warn = _rows.where((r) => r['status'] == 'warning').length;
    final err = _rows.where((r) => r['status'] == 'error').length;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Wrap(spacing: 8, runSpacing: 6, children: [
            _chip('ready', ok, Colors.green.shade600),
            _chip('to check', warn, Colors.orange.shade700),
            _chip('with errors', err, Colors.red.shade600),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Text(
          'Students go into $_className. Rows with errors are left out. Untick any row you do not want.',
          style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
      ),
      if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: ErrorBox(_error!)),
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          itemCount: _rows.length,
          itemBuilder: (_, i) {
            final r = _rows[i];
            final idx = (r['index'] as num).toInt();
            final status = r['status'].toString();
            final notes = ((r['notes'] as List?) ?? const []).map((e) => e.toString()).toList();
            final isErr = status == 'error';
            final on = !isErr && !_off.contains(idx);
            final details = [
              if ((r['dob'] ?? '').toString().isNotEmpty) r['dob'].toString(),
              if ((r['gender'] ?? '').toString().isNotEmpty) r['gender'].toString(),
              r['type'].toString(),
              if ((r['contact'] ?? '').toString().isNotEmpty) r['contact'].toString(),
            ].join(' - ');
            return Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: isErr ? null : () => setState(() => on ? _off.add(idx) : _off.remove(idx)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Checkbox(
                      value: on,
                      onChanged: isErr ? null : (v) => setState(() => v == true ? _off.remove(idx) : _off.add(idx)),
                    ),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          (r['name'] ?? '').toString().isEmpty ? 'Row ${r['line']} (no name)' : r['name'].toString(),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (!isErr) Text(details, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        for (final n in notes)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(n, style: t.bodySmall?.copyWith(color: _statusColor(status), fontWeight: FontWeight.w600)),
                          ),
                      ]),
                    ),
                    Text('Row ${r['line']}', style: t.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }

  Widget _doneView() {
    final t = Theme.of(context).textTheme;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Row(children: [
          AccentIcon(Icons.check_circle, color: Colors.green.shade600, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Text('${_added.length} student${_added.length == 1 ? '' : 's'} added to $_className.',
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            for (final a in _added)
              Card(
                child: ListTile(
                  title: Text(a['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: Text(a['reg_number'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
          ],
        ),
      ),
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(
                      text: _added.map((a) => '${a['reg_number']}\t${a['name']}').join('\n')));
                  _snack('Registration numbers copied.');
                },
                child: const Text('Copy list'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.pop(context, 'Saved ${_added.length} student(s).'),
                child: const Text('Done'),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}
