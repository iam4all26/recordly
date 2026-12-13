import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

Map<String, dynamic> _map(dynamic m) => Map<String, dynamic>.from(m as Map);

void _say(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

const _catNames = {'applicant': 'Applicant forms', 'student': 'Student documents', 'staff': 'Staff documents', 'parent': 'Parent letters'};

const _starter = '''<p><strong>Ref:</strong> {REG_NO}</p>
<p><strong>Date:</strong> {TODAY_DATE}</p>
<p>Dear Sir/Madam,</p>
<p>This letter is to confirm that <strong>{NAME}</strong> is a student of <strong>{CLASS}</strong> at {SCHOOL_NAME} for the {SESSION} academic session.</p>
<p>Yours faithfully,</p>
<p><strong>The Proprietor</strong><br>{SCHOOL_NAME}</p>''';

/// Document Factory: build letter and form templates, then print them as PDF for one person, a class or numbered forms.
class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key});

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  List<Map<String, dynamic>> _templates = [], _classes = [];
  List<String> _tags = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = _map(await ref.read(appProvider.notifier).authed('GET', 'documents/templates'));
      _templates = _maps(d['templates']);
      _classes = _maps(d['classes']);
      _tags = ((d['tags'] as List?) ?? const []).map((e) => '$e').toList();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _edit([int? id]) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _TemplateEditor(id: id, tags: _tags)));
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(title: const Text('Document factory'), bottom: const TabBar(tabs: [Tab(text: 'Generate'), Tab(text: 'Templates')])),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(children: [
                _GenerateTab(templates: _templates, classes: _classes, error: _error),
                RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
                    if (_error != null) ErrorBox(_error!),
                    FilledButton(onPressed: () => _edit(), child: const Text('New template')),
                    const SizedBox(height: 12),
                    if (_templates.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No templates yet.'))),
                    for (final t in _templates)
                      Card(
                        child: ListTile(
                          title: Text('${t['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(_catNames['${t['category']}'] ?? '${t['category']}'),
                          trailing: const Icon(Icons.edit),
                          onTap: () => _edit((t['id'] as num).toInt()),
                        ),
                      ),
                  ]),
                ),
              ]),
      ),
    );
  }
}

class _GenerateTab extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> templates, classes;
  final String? error;
  const _GenerateTab({required this.templates, required this.classes, this.error});

  @override
  ConsumerState<_GenerateTab> createState() => _GenerateTabState();
}

class _GenerateTabState extends ConsumerState<_GenerateTab> {
  int? _templateId, _classId, _targetId;
  String _mode = 'single', _type = 'student', _targetName = '';
  List<Map<String, dynamic>> _found = [];
  final _find = TextEditingController();
  final _prefix = TextEditingController();
  final _start = TextEditingController(text: '1');
  final _end = TextEditingController(text: '20');
  final _pad = TextEditingController(text: '4');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _find.dispose();
    _prefix.dispose();
    _start.dispose();
    _end.dispose();
    _pad.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_find.text.trim().length < 2) return;
    try {
      final d = _map(await ref.read(appProvider.notifier).authed('GET', 'documents/people', query: {'type': _type, 'q': _find.text.trim()}));
      setState(() => _found = _maps(d['people']));
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not search. Check your connection.');
    }
  }

  Future<void> _go() async {
    final q = <String, dynamic>{'template_id': _templateId, 'mode': _mode};
    if (_templateId == null) {
      setState(() => _error = 'Choose a template first.');
      return;
    }
    if (_mode == 'single') {
      if (_targetId == null) {
        setState(() => _error = 'Choose the person.');
        return;
      }
      q['target_type'] = _type;
      q['target_id'] = _targetId;
    } else if (_mode == 'class') {
      if (_classId == null) {
        setState(() => _error = 'Choose a class.');
        return;
      }
      q['class_id'] = _classId;
    } else {
      q['seq_start'] = int.tryParse(_start.text.trim()) ?? 0;
      q['seq_end'] = int.tryParse(_end.text.trim()) ?? 0;
      q['seq_prefix'] = _prefix.text.trim();
      q['seq_padding'] = int.tryParse(_pad.text.trim()) ?? 4;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = _map(await ref.read(appProvider.notifier).authed('GET', 'documents/generate', query: q));
      final saved = await saveDownload(dialogTitle: 'Save document', fileName: '${d['filename']}', allowedExtensions: const ['pdf'], bytes: base64Decode('${d['pdf']}'));
      if (saved == null) _error = 'Not saved.';
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'The PDF could not be made. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (widget.error != null) ErrorBox(widget.error!),
      PickField<int?>(
        value: _templateId,
        decoration: const InputDecoration(labelText: 'Template'),
        items: [
          for (final x in widget.templates)
            DropdownMenuItem<int?>(value: (x['id'] as num).toInt(), child: Text('${x['title']}  (${_catNames['${x['category']}'] ?? x['category']})', overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() {
          _templateId = v;
          final cat = widget.templates.firstWhere((x) => (x['id'] as num).toInt() == v, orElse: () => {})['category'];
          if (cat == 'staff' && _type != 'staff') {
            _type = 'staff';
            _targetId = null;
            _found = [];
          } else if (cat != null && cat != 'staff' && _type == 'staff') {
            _type = 'student';
            _targetId = null;
            _found = [];
          }
        }),
      ),
      const SizedBox(height: 14),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'single', label: Text('Person')),
          ButtonSegment(value: 'class', label: Text('Class')),
          ButtonSegment(value: 'sequence', label: Text('Forms')),
        ],
        selected: {_mode},
        onSelectionChanged: (s) => setState(() => _mode = s.first),
      ),
      const SizedBox(height: 14),
      if (_mode == 'single') ...[
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'student', label: Text('Student')), ButtonSegment(value: 'staff', label: Text('Staff'))],
          selected: {_type},
          onSelectionChanged: (s) => setState(() {
            _type = s.first;
            _targetId = null;
            _found = [];
          }),
        ),
        const SizedBox(height: 10),
        if (_targetId != null)
          Card(child: ListTile(title: Text(_targetName, style: const TextStyle(fontWeight: FontWeight.w700)), trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _targetId = null)))),
        if (_targetId == null) ...[
          TextField(
            controller: _find,
            decoration: InputDecoration(labelText: _type == 'student' ? 'Find student by name or reg number' : 'Find staff by name', suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _search)),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
          ),
          for (final p in _found)
            ListTile(
              dense: true,
              title: Text('${p['name']}'),
              subtitle: Text('${p['extra']}  ${p['sub']}'.trim()),
              onTap: () => setState(() {
                _targetId = (p['id'] as num).toInt();
                _targetName = '${p['name']}';
                _found = [];
              }),
            ),
        ],
      ] else if (_mode == 'class') ...[
        PickField<int?>(
          value: _classId,
          decoration: const InputDecoration(labelText: 'Class'),
          items: [for (final c in widget.classes) DropdownMenuItem<int?>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
          onChanged: (v) => setState(() => _classId = v),
        ),
        const SizedBox(height: 6),
        Text('One page for every active student in the class (up to 200).', style: t.bodySmall),
      ] else ...[
        TextField(controller: _prefix, decoration: const InputDecoration(labelText: 'Number prefix, for example ADM/26/')),
        const SizedBox(height: 10),
        TextField(controller: _start, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'First number')),
        const SizedBox(height: 10),
        TextField(controller: _end, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Last number (100 forms at most)')),
        const SizedBox(height: 10),
        TextField(controller: _pad, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Digits (4 gives 0001)')),
        const SizedBox(height: 6),
        Text('Blank forms with a number on each, to be filled in by hand.', style: t.bodySmall),
      ],
      const SizedBox(height: 16),
      if (_error != null) ErrorBox(_error!),
      FilledButton(onPressed: _busy ? null : _go, child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Create PDF')),
    ]);
  }
}

class _TemplateEditor extends ConsumerStatefulWidget {
  final int? id;
  final List<String> tags;
  const _TemplateEditor({this.id, required this.tags});

  @override
  ConsumerState<_TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateEditorState extends ConsumerState<_TemplateEditor> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _cat = 'student';
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.id != null) {
      try {
        final t = _map(_map(await ref.read(appProvider.notifier).authed('GET', 'documents/templates', query: {'id': widget.id}))['template']);
        _title.text = '${t['title']}';
        _body.text = '${t['content']}';
        _cat = '${t['category']}';
      } on ApiException catch (e) {
        _error = e.message;
      } catch (_) {
        _error = 'Could not load. Check your connection.';
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  void _insert(String tag) {
    final sel = _body.selection;
    final text = _body.text;
    final at = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    _body.value = TextEditingValue(text: text.replaceRange(at, end, tag), selection: TextSelection.collapsed(offset: at + tag.length));
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'documents/templates/save',
          body: {if (widget.id != null) 'id': widget.id, 'title': _title.text.trim(), 'category': _cat, 'content': _body.text});
      if (mounted) Navigator.pop(context, true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete template?'),
        content: Text('Delete "${_title.text}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'documents/templates/delete', body: {'id': widget.id});
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not delete. Check your connection.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.id == null ? 'New template' : 'Edit template')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
              const SizedBox(height: 12),
              PickField<String>(
                value: _cat,
                decoration: const InputDecoration(labelText: 'Made for'),
                items: [for (final e in _catNames.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => _cat = v ?? 'student'),
              ),
              const SizedBox(height: 12),
              Text('Tap a tag to put it where the cursor is. It is replaced with the real value when the PDF is made.', style: t.bodySmall),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: [for (final tag in widget.tags) ActionChip(label: Text(tag), onPressed: () => _insert(tag))]),
              const SizedBox(height: 12),
              TextField(
                controller: _body,
                minLines: 12,
                maxLines: 30,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(labelText: 'Document text (simple HTML: p, strong, br, table, h3)', alignLabelWithHint: true),
              ),
              const SizedBox(height: 8),
              if (_body.text.trim().isEmpty)
                OutlinedButton(onPressed: () => setState(() => _body.text = _starter), child: const Text('Start from a simple letter')),
              const SizedBox(height: 12),
              if (_error != null) ErrorBox(_error!),
              FilledButton(onPressed: _busy ? null : _save, child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save template')),
              if (widget.id != null) ...[
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _busy ? null : _delete, child: const Text('Delete template')),
              ],
            ]),
    );
  }
}
