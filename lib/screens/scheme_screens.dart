import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

/// Scheme of work: weekly topics for each class, subject and term.
/// Everyone on staff can read it; the admin and head teacher can edit, paste a list or import a ready-made pack.
class SchemeScreen extends ConsumerStatefulWidget {
  const SchemeScreen({super.key});

  @override
  ConsumerState<SchemeScreen> createState() => _SchemeScreenState();
}

class _SchemeScreenState extends ConsumerState<SchemeScreen> {
  List<Map<String, dynamic>> _classes = [], _subjects = [], _terms = [], _weeks = [];
  Map<String, dynamic>? _stats;
  bool _canEdit = false, _loading = true, _busy = false;
  int? _classId, _subjectId, _term;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'scheme', query: {
        if (_classId != null) 'class_id': _classId,
        if (_classId != null && _subjectId != null) 'subject_id': _subjectId,
        if (_term != null) 'term': _term,
      }) as Map);
      _canEdit = d['can_edit'] == true;
      _classes = _maps(d['classes']);
      _subjects = _maps(d['subjects']);
      _terms = _maps(d['terms']);
      _weeks = _maps(d['weeks']);
      _stats = d['stats'] is Map ? Map<String, dynamic>.from(d['stats'] as Map) : null;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  bool get _ready => _classId != null && _subjectId != null && _term != null;

  Future<void> _pdf() async {
    setState(() => _busy = true);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'scheme/pdf', query: {'class_id': _classId, 'subject_id': _subjectId, 'term': _term}) as Map);
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: 'Save scheme of work',
        fileName: '${d['filename']}',
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The PDF could not be saved.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _say(context, err ?? 'PDF saved.');
  }

  Future<void> _edit() async {
    final done = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _SchemeEditScreen(classId: _classId!, subjectId: _subjectId!, term: _term!, weeks: _weeks),
    ));
    if (done == true && mounted) {
      _say(context, 'Scheme of work saved.');
      _load();
    }
  }

  Future<void> _paste() async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Paste a list'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('One line for each week:\nWeek | Topic | Objectives\n\nExample:\n1 | Fractions | Add and subtract fractions'),
            const SizedBox(height: 10),
            TextField(controller: ctrl, minLines: 6, maxLines: 10, decoration: const InputDecoration(labelText: 'Your list')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Import')),
        ],
      ),
    );
    ctrl.dispose();
    if (text == null || text.trim().isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      final d = await _ctrl.authed('POST', 'scheme/bulk', body: {'class_id': _classId, 'subject_id': _subjectId, 'term': _term, 'text': text});
      if (mounted) _say(context, (d is Map ? d['message'] : null)?.toString() ?? 'Imported.');
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    }
    if (mounted) {
      setState(() => _busy = false);
      _load();
    }
  }

  Future<void> _library() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SchemeLibraryScreen()));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scheme of work'),
        actions: [
          if (_ready) IconButton(tooltip: 'Save as PDF', icon: const Icon(Icons.picture_as_pdf_outlined), onPressed: _busy ? null : _pdf),
          if (_canEdit)
            PopupMenuButton<String>(
              onSelected: (v) => v == 'paste' ? (_ready ? _paste() : _say(context, 'Choose a class, subject and term first.')) : _library(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'paste', child: Text('Paste a list')),
                PopupMenuItem(value: 'library', child: Text('Import a ready-made pack')),
              ],
            ),
        ],
      ),
      floatingActionButton: (_canEdit && _ready && !_loading) ? FloatingActionButton.extended(onPressed: _edit, icon: const Icon(Icons.edit), label: const Text('Edit')) : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            if (_busy) const LinearProgressIndicator(minHeight: 3),
            if (_error != null) ErrorBox(_error!),
            PickField<int>(
              value: _classId,
              decoration: const InputDecoration(labelText: 'Class'),
              items: [for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
              onChanged: (v) {
                _classId = v;
                _subjectId = null;
                _load();
              },
            ),
            PickField<int>(
              value: _subjectId,
              decoration: const InputDecoration(labelText: 'Subject'),
              items: [for (final s in _subjects) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
              onChanged: _classId == null
                  ? null
                  : (v) {
                      _subjectId = v;
                      _load();
                    },
            ),
            PickField<int>(
              value: _term,
              decoration: const InputDecoration(labelText: 'Term'),
              items: [for (final t in _terms) DropdownMenuItem(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
              onChanged: (v) {
                _term = v;
                _load();
              },
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: CircularProgressIndicator()))
            else if (!_ready)
              const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: Text('Choose a class, subject and term.')))
            else ...[
              if (_stats != null && (_stats!['total'] as num) > 0)
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: const Icon(Icons.insights_outlined),
                    title: Text('${_stats!['total']} topics planned'),
                    subtitle: Text('${_stats!['approved']} lesson notes approved, ${_stats!['pending']} pending'),
                    trailing: Text('${_stats!['coverage']}%', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
                  ),
                ),
              for (final w in _weeks)
                if (('${w['title']}').isNotEmpty || _canEdit)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: CircleAvatar(child: Text('${w['week']}')),
                        title: Text(('${w['title']}').isEmpty ? 'Not planned yet' : '${w['title']}',
                            style: TextStyle(fontWeight: FontWeight.w700, color: ('${w['title']}').isEmpty ? cs.onSurfaceVariant : null)),
                        subtitle: ('${w['objectives']}').isEmpty ? null : Text('${w['objectives']}'),
                        trailing: w['note_status'] == null
                            ? null
                            : Text(w['note_status'] == 'approved' ? 'Note approved' : 'Note ${w['note_status']}',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: w['note_status'] == 'approved' ? Colors.green.shade700 : Colors.orange.shade800)),
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SchemeEditScreen extends ConsumerStatefulWidget {
  final int classId, subjectId, term;
  final List<Map<String, dynamic>> weeks;
  const _SchemeEditScreen({required this.classId, required this.subjectId, required this.term, required this.weeks});

  @override
  ConsumerState<_SchemeEditScreen> createState() => _SchemeEditScreenState();
}

class _SchemeEditScreenState extends ConsumerState<_SchemeEditScreen> {
  late final List<TextEditingController> _titles, _objs;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titles = [for (final w in widget.weeks) TextEditingController(text: '${w['title']}')];
    _objs = [for (final w in widget.weeks) TextEditingController(text: '${w['objectives']}')];
  }

  @override
  void dispose() {
    for (final c in [..._titles, ..._objs]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'scheme/save', body: {
        'class_id': widget.classId,
        'subject_id': widget.subjectId,
        'term': widget.term,
        'weeks': [
          for (var i = 0; i < widget.weeks.length; i++)
            {'week': widget.weeks[i]['week'], 'title': _titles[i].text.trim(), 'objectives': _objs[i].text.trim()},
        ],
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection and try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit scheme of work')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _busy ? null : _save,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
            ),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), children: [
        if (_error != null) ErrorBox(_error!),
        const Text('Leave a week empty if nothing is planned. Clearing a topic removes that week.'),
        const SizedBox(height: 10),
        for (var i = 0; i < widget.weeks.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Week ${widget.weeks[i]['week']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  TextField(controller: _titles[i], maxLength: 255, decoration: const InputDecoration(labelText: 'Topic', counterText: '')),
                  const SizedBox(height: 8),
                  TextField(controller: _objs[i], minLines: 1, maxLines: 4, decoration: const InputDecoration(labelText: 'Objectives or notes')),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Ready-made scheme packs from the global library.
class SchemeLibraryScreen extends ConsumerStatefulWidget {
  const SchemeLibraryScreen({super.key});

  @override
  ConsumerState<SchemeLibraryScreen> createState() => _SchemeLibraryScreenState();
}

class _SchemeLibraryScreenState extends ConsumerState<SchemeLibraryScreen> {
  List<Map<String, dynamic>> _packs = [];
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
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'scheme/library') as Map);
      _packs = _maps(d['packs']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scheme packs')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              ErrorBox(_error!)
            else if (_packs.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: Text('No packs are available yet.')))
            else
              for (final p in _packs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: Icon(p['locked'] == true ? Icons.lock_outline : Icons.library_books_outlined),
                      title: Text('${p['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text([
                        if (('${p['source']}').isNotEmpty) '${p['source']}',
                        if (p['premium'] == true) 'Premium',
                      ].join('  |  ')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: p['locked'] == true
                          ? () => _say(context, 'This is a Premium pack. Upgrade the school plan to import it.')
                          : () async {
                              final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _SchemeMapScreen(packId: (p['id'] as num).toInt())));
                              if (done == true && context.mounted) Navigator.of(context).pop();
                            },
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _SchemeMapScreen extends ConsumerStatefulWidget {
  final int packId;
  const _SchemeMapScreen({required this.packId});

  @override
  ConsumerState<_SchemeMapScreen> createState() => _SchemeMapScreenState();
}

class _SchemeMapScreenState extends ConsumerState<_SchemeMapScreen> {
  String _title = '';
  List<Map<String, dynamic>> _pairs = [], _classes = [], _subjects = [];
  final Map<int, int?> _cls = {}, _sub = {};
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'scheme/library/pairs', query: {'id': widget.packId}) as Map);
      _title = '${d['title']}';
      _pairs = _maps(d['pairs']);
      _classes = _maps(d['classes']);
      _subjects = _maps(d['subjects']);
      String n(dynamic v) => '$v'.trim().toLowerCase();
      for (var i = 0; i < _pairs.length; i++) {
        // suggest a match when the names are the same
        for (final c in _classes) {
          if (n(c['name']) == n(_pairs[i]['class_label'])) {
            _cls[i] = (c['id'] as num).toInt();
            for (final s in _subjects) {
              if ((s['class_id'] as num).toInt() == _cls[i] && n(s['name']) == n(_pairs[i]['subject_label'])) _sub[i] = (s['id'] as num).toInt();
            }
            break;
          }
        }
      }
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _import() async {
    final maps = [
      for (var i = 0; i < _pairs.length; i++)
        if (_cls[i] != null && _sub[i] != null)
          {'class_label': _pairs[i]['class_label'], 'subject_label': _pairs[i]['subject_label'], 'local_class_id': _cls[i], 'local_subject_id': _sub[i]},
    ];
    if (maps.isEmpty) return setState(() => _error = 'Match at least one class and subject.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'scheme/library/import', body: {'id': widget.packId, 'mappings': maps});
      if (!mounted) return;
      _say(context, (d is Map ? d['message'] : null)?.toString() ?? 'Imported.');
      Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not import. Check your connection and try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final matched = [for (var i = 0; i < _pairs.length; i++) if (_cls[i] != null && _sub[i] != null) i].length;
    return Scaffold(
      appBar: AppBar(title: Text(_title.isEmpty ? 'Import pack' : _title)),
      bottomNavigationBar: _loading || _pairs.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: _busy ? null : _import,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text('Import $matched matched'),
                  ),
                ),
              ),
            ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), children: [
        if (_loading)
          const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
        else ...[
          if (_error != null) ErrorBox(_error!),
          if (_pairs.isNotEmpty) const Text('Match each part of the pack to a class and subject in your school. Only matched rows are imported. Existing weeks with the same number are replaced.'),
          const SizedBox(height: 10),
          for (var i = 0; i < _pairs.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${_pairs[i]['class_label']}  |  ${_pairs[i]['subject_label']}', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    Text('${_pairs[i]['topics']} topics', style: tt.bodySmall),
                    PickField<int>(
                      value: _cls[i],
                      decoration: const InputDecoration(labelText: 'Your class'),
                      items: [for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
                      onChanged: (v) => setState(() {
                        _cls[i] = v;
                        _sub[i] = null;
                      }),
                    ),
                    PickField<int>(
                      value: _sub[i],
                      decoration: const InputDecoration(labelText: 'Your subject'),
                      items: [
                        for (final s in _subjects)
                          if ((s['class_id'] as num).toInt() == _cls[i]) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}')),
                      ],
                      onChanged: _cls[i] == null ? null : (v) => setState(() => _sub[i] = v),
                    ),
                  ]),
                ),
              ),
            ),
        ],
      ]),
    );
  }
}
