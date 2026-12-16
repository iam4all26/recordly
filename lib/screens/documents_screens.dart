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

Widget _dfHeader(BuildContext context, String title, {Widget? trailing}) => CurvedHeader(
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
            Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
            if (trailing != null) trailing,
          ]),
        ),
      ),
    );

Widget _dfPill(ColorScheme cs, String label, IconData icon, bool on, VoidCallback onTap) => InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Container(
        height: 42,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: on ? cs.primary : cs.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 17, color: on ? cs.onPrimary : cs.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: on ? cs.onPrimary : cs.onSurface))),
        ]),
      ),
    );

/// Document Factory: build letter and form templates, then print them as PDF for one person, a class or numbered forms.
class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key});

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);
  List<Map<String, dynamic>> _templates = [], _classes = [];
  List<String> _tags = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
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

  Future<void> _deleteTemplate(Map<String, dynamic> t) async {
    final cs = Theme.of(context).colorScheme;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: cs.error.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(Icons.delete_outline, color: cs.error, size: 30),
            ),
            const SizedBox(height: 14),
            const Text('Delete template?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('Delete "${t['title']}"? This cannot be undone.', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'documents/templates/delete', body: {'id': t['id']});
      _load();
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not delete. Check your connection.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _dfHeader(context, 'Document Factory'),
        TabBar(
          controller: _tab,
          indicatorColor: cs.primary,
          labelColor: cs.primary,
          unselectedLabelColor: cs.onSurfaceVariant,
          labelStyle: const TextStyle(fontWeight: FontWeight.w800),
          tabs: const [
            Tab(icon: Icon(Icons.description_outlined, size: 20), text: 'Generate', iconMargin: EdgeInsets.only(bottom: 2)),
            Tab(icon: Icon(Icons.school_outlined, size: 20), text: 'Templates', iconMargin: EdgeInsets.only(bottom: 2)),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(controller: _tab, children: [
                  _GenerateTab(templates: _templates, classes: _classes, error: _error),
                  RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                      if (_error != null) ErrorBox(_error!),
                      FilledButton.icon(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('New template')),
                      const SizedBox(height: 14),
                      if (_templates.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No templates yet.', style: TextStyle(color: cs.onSurfaceVariant)))),
                      for (final t in _templates)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => _edit((t['id'] as num).toInt()),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                              child: Row(children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                                  child: Icon(Icons.description_outlined, color: cs.primary),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('${t['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                    Text(_catNames['${t['category']}'] ?? '${t['category']}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                                  ]),
                                ),
                                Icon(Icons.edit_outlined, color: cs.primary, size: 20),
                                PopupMenuButton<String>(
                                  onSelected: (v) => v == 'edit' ? _edit((t['id'] as num).toInt()) : _deleteTemplate(t),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                                  ],
                                ),
                              ]),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ]),
        ),
      ]),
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
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
      if (widget.error != null) ErrorBox(widget.error!),
      PickCard<int?>(
        value: _templateId,
        label: 'Template',
        icon: Icons.description_outlined,
        hint: 'Choose a template',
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
      Row(children: [
        Expanded(child: _dfPill(cs, 'Person', Icons.person_outline, _mode == 'single', () => setState(() => _mode = 'single'))),
        const SizedBox(width: 8),
        Expanded(child: _dfPill(cs, 'Class', Icons.groups_outlined, _mode == 'class', () => setState(() => _mode = 'class'))),
        const SizedBox(width: 8),
        Expanded(child: _dfPill(cs, 'Forms', Icons.assignment_outlined, _mode == 'sequence', () => setState(() => _mode = 'sequence'))),
      ]),
      const SizedBox(height: 12),
      if (_mode == 'single') ...[
        Row(children: [
          Expanded(
            child: _dfPill(cs, 'Student', Icons.school_outlined, _type == 'student', () => setState(() {
                  _type = 'student';
                  _targetId = null;
                  _found = [];
                })),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _dfPill(cs, 'Staff', Icons.badge_outlined, _type == 'staff', () => setState(() {
                  _type = 'staff';
                  _targetId = null;
                  _found = [];
                })),
          ),
        ]),
        const SizedBox(height: 12),
        if (_targetId != null)
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.primary.withValues(alpha: 0.4)),
            ),
            child: Row(children: [
              Icon(Icons.check_circle, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(_targetName, style: const TextStyle(fontWeight: FontWeight.w800))),
              IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _targetId = null)),
            ]),
          ),
        if (_targetId == null) ...[
          TextField(
            controller: _find,
            decoration: InputDecoration(
              hintText: _type == 'student' ? 'Find student by name or reg no...' : 'Find staff by name...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _search),
            ),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
          ),
          for (final p in _found)
            Container(
              margin: const EdgeInsets.only(top: 8),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: ListTile(
                dense: true,
                title: Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${p['extra']}  ${p['sub']}'.trim()),
                onTap: () => setState(() {
                  _targetId = (p['id'] as num).toInt();
                  _targetName = '${p['name']}';
                  _found = [];
                }),
              ),
            ),
        ],
      ] else if (_mode == 'class') ...[
        PickCard<int?>(
          value: _classId,
          label: 'Class',
          icon: Icons.groups_outlined,
          hint: 'Choose a class',
          items: [for (final c in widget.classes) DropdownMenuItem<int?>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
          onChanged: (v) => setState(() => _classId = v),
        ),
        const SizedBox(height: 8),
        Text('One page for every active student in the class (up to 200).', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
      ] else ...[
        TextField(controller: _prefix, decoration: const InputDecoration(labelText: 'Number prefix, for example ADM/26/')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: TextField(controller: _start, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'First number'))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: _end, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Last number'))),
        ]),
        const SizedBox(height: 10),
        TextField(controller: _pad, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Digits (4 gives 0001)')),
        const SizedBox(height: 8),
        Text('Blank forms with a number on each, to be filled in by hand. 100 forms at most.', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
      ],
      const SizedBox(height: 16),
      if (_error != null) ErrorBox(_error!),
      FilledButton.icon(
        onPressed: _busy ? null : _go,
        icon: _busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.picture_as_pdf_outlined),
        label: const Text('Create PDF'),
      ),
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
    final cs = Theme.of(context).colorScheme;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: cs.error.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(Icons.delete_outline, color: cs.error, size: 30),
            ),
            const SizedBox(height: 14),
            const Text('Delete template?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('Delete "${_title.text}"? This cannot be undone.', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete'),
                ),
              ),
            ]),
          ]),
        ),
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
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _dfHeader(context, widget.id == null ? 'New Template' : 'Edit Template'),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                  TextField(
                    controller: _title,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Title', prefixIcon: Icon(Icons.description_outlined)),
                  ),
                  const SizedBox(height: 12),
                  PickCard<String>(
                    value: _cat,
                    label: 'Made for',
                    icon: Icons.groups_outlined,
                    items: [for (final e in _catNames.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: (v) => setState(() => _cat = v ?? 'student'),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Text('Available tags', style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
                    const SizedBox(width: 6),
                    Expanded(child: Text('(tap to insert)', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final tag in widget.tags)
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => _insert(tag),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
                          ),
                          child: Text(tag, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.primary)),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  Text('A tag is replaced with the real value when the PDF is made.', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _body,
                    minLines: 12,
                    maxLines: 30,
                    keyboardType: TextInputType.multiline,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                    decoration: const InputDecoration(labelText: 'Document text (HTML)', helperText: 'Simple HTML: p, strong, br, table, h3', alignLabelWithHint: true),
                  ),
                  const SizedBox(height: 8),
                  if (_body.text.trim().isEmpty)
                    OutlinedButton(onPressed: () => setState(() => _body.text = _starter), child: const Text('Start from a simple letter')),
                  const SizedBox(height: 12),
                  if (_error != null) ErrorBox(_error!),
                  FilledButton.icon(
                    onPressed: _busy ? null : _save,
                    icon: _busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                    label: const Text('Save changes'),
                  ),
                  if (widget.id != null) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _busy ? null : _delete,
                      style: TextButton.styleFrom(foregroundColor: cs.error),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete template'),
                    ),
                  ],
                ]),
        ),
      ]),
    );
  }
}
