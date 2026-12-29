import 'premium_crown.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'rk_kit.dart';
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
      final saved = await saveDownload(
        dialogTitle: 'Save scheme of work',
        fileName: '${d['filename']}',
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
    if (err != null) _say(context, err);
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
      builder: (c) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const RkTile(Icons.content_paste_go_outlined, size: 52),
              const SizedBox(height: 12),
              Text('Paste a list', style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text('One line for each week:\nWeek | Topic | Objectives\n\nExample:\n1 | Fractions | Add and subtract fractions',
                  style: Theme.of(c).textTheme.bodyMedium?.copyWith(color: Theme.of(c).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 12),
              TextField(controller: ctrl, minLines: 6, maxLines: 10, decoration: const InputDecoration(labelText: 'Your list')),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel'))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Import'))),
              ]),
            ]),
          ),
        ),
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

  Widget _pdfBtn(VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Material(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.picture_as_pdf_outlined, size: 20, color: Colors.white),
                SizedBox(width: 6),
                Text('Save as PDF', maxLines: 1, softWrap: false, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white)),
              ]),
            ),
          ),
        ),
      );

  Widget _hbtn(IconData icon, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Material(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Icon(icon, color: Colors.white)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      floatingActionButton: (_canEdit && _ready && !_loading)
          ? FloatingActionButton.extended(
              onPressed: _edit,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              icon: const Icon(Icons.edit),
              label: const Text('Edit', style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      body: Column(children: [
        RkHeader(
          'Scheme of work',
          subtitle: 'Weekly topics for each subject',
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (_ready) _pdfBtn(_busy ? null : _pdf),
            if (_canEdit)
              PopupMenuButton<String>(
                shape: rkMenuShape(),
                onSelected: (v) => v == 'paste' ? (_ready ? _paste() : _say(context, 'Choose a class, subject and term first.')) : _library(),
                itemBuilder: (_) => [
                  rkMenuItem(context, 'paste', Icons.content_paste_go_outlined, 'Paste a list'),
                  rkMenuItem(context, 'library', Icons.library_books_outlined, 'Import a ready-made pack'),
                ],
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.more_vert, color: Colors.white),
                  ),
                ),
              ),
          ]),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 10)],
                PickCard<int>(
                  label: 'Class',
                  icon: Icons.class_outlined,
                  value: _classId,
                  items: [for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
                  onChanged: (v) {
                    _classId = v;
                    _subjectId = null;
                    _load();
                  },
                ),
                const SizedBox(height: 10),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: PickCard<int>(
                      label: 'Subject',
                      icon: Icons.menu_book_outlined,
                      value: _subjectId,
                      items: [for (final s in _subjects) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
                      onChanged: _classId == null
                          ? null
                          : (v) {
                              _subjectId = v;
                              _load();
                            },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PickCard<int>(
                      label: 'Term',
                      icon: Icons.layers_outlined,
                      value: _term,
                      items: [for (final t in _terms) DropdownMenuItem(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
                      onChanged: (v) {
                        _term = v;
                        _load();
                      },
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                if (_loading)
                  const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: CircularProgressIndicator()))
                else if (!_ready)
                  const RkEmpty('Choose a class, subject and term.', icon: Icons.checklist)
                else ...[
                  if (_stats != null && (_stats!['total'] as num) > 0)
                    RkCard(
                      accent: cs.primary,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const RkTile(Icons.insights_outlined),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${_stats!['total']} topics planned', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                              Text('${_stats!['approved']} lesson notes approved, ${_stats!['pending']} pending',
                                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                            ]),
                          ),
                          Text('${_stats!['coverage']}%', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
                        ]),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: ((_stats!['coverage'] as num).toDouble().clamp(0, 100)) / 100,
                            backgroundColor: cs.outlineVariant.withValues(alpha: 0.5),
                          ),
                        ),
                      ]),
                    ),
                  for (final w in _weeks)
                    if (('${w['title']}').isNotEmpty || _canEdit)
                      RkCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), shape: BoxShape.circle),
                            child: Text('${w['week']}', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(('${w['title']}').isEmpty ? 'Not planned yet' : '${w['title']}',
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: ('${w['title']}').isEmpty ? cs.onSurfaceVariant : null)),
                              if (('${w['objectives']}').isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text('${w['objectives']}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                ),
                              if (w['note_status'] != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: RkPill(w['note_status'] == 'approved' ? 'Note approved' : 'Note ${w['note_status']}',
                                      w['note_status'] == 'approved' ? Colors.green.shade700 : Colors.orange.shade800),
                                ),
                            ]),
                          ),
                        ]),
                      ),
                ],
              ],
            ),
          ),
        ),
      ]),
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
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: RkButton('Save', icon: Icons.check, busy: _busy, onPressed: _save),
        ),
      ),
      body: Column(children: [
        const RkHeader('Edit scheme of work', subtitle: 'One topic for each week'),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 16), children: [
            if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 10)],
            const RkInfo('Leave a week empty if nothing is planned. Clearing a topic removes that week.'),
            const SizedBox(height: 14),
            for (var i = 0; i < widget.weeks.length; i++)
              RkCard(
                margin: const EdgeInsets.only(bottom: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), shape: BoxShape.circle),
                      child: Text('${widget.weeks[i]['week']}', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 10),
                    Text('Week ${widget.weeks[i]['week']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 10),
                  TextField(controller: _titles[i], maxLength: 255, decoration: rkDeco(context, 'Topic', Icons.title).copyWith(counterText: '')),
                  const SizedBox(height: 10),
                  TextField(controller: _objs[i], minLines: 1, maxLines: 4, decoration: rkDeco(context, 'Objectives or notes', Icons.notes_outlined)),
                ]),
              ),
          ]),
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
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        const RkHeader('Scheme packs', subtitle: 'Ready-made schemes of work'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (_loading)
                  const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
                else if (_error != null)
                  ErrorBox(_error!)
                else if (_packs.isEmpty)
                  const RkEmpty('No packs are available yet.', icon: Icons.library_books_outlined)
                else
                  for (final p in _packs)
                    RkCard(
                      margin: const EdgeInsets.only(bottom: 10),
                      onTap: p['locked'] == true
                          ? () => _say(context, 'This is a Premium pack. Upgrade the school plan to import it.')
                          : () async {
                              final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _SchemeMapScreen(packId: (p['id'] as num).toInt())));
                              if (done == true && context.mounted) Navigator.of(context).pop();
                            },
                      child: Row(children: [
                        RkTile(p['locked'] == true ? Icons.lock_outline : Icons.library_books_outlined,
                            color: p['locked'] == true ? Colors.orange.shade700 : null),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${p['title']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            const SizedBox(height: 4),
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              if (('${p['source']}').isNotEmpty) RkPill('${p['source']}', cs.primary),
                              if (p['premium'] == true) const Row(mainAxisSize: MainAxisSize.min, children: [PremiumCrown(size: 14), SizedBox(width: 4), Text('Premium', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFB45309)))]),
                            ]),
                          ]),
                        ),
                        Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                      ]),
                    ),
              ],
            ),
          ),
        ),
      ]),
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
    final cs = Theme.of(context).colorScheme;
    final matched = [for (var i = 0; i < _pairs.length; i++) if (_cls[i] != null && _sub[i] != null) i].length;
    return Scaffold(
      bottomNavigationBar: _loading || _pairs.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: RkButton('Import $matched matched', icon: Icons.download_done, busy: _busy, onPressed: _import),
              ),
            ),
      body: Column(children: [
        RkHeader(_title.isEmpty ? 'Import pack' : _title, subtitle: 'Match the pack to your classes'),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 16), children: [
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 10)],
              if (_pairs.isNotEmpty) ...[
                const RkInfo('Match each part of the pack to a class and subject in your school. Only matched rows are imported. Existing weeks with the same number are replaced.'),
                const SizedBox(height: 14),
              ],
              for (var i = 0; i < _pairs.length; i++)
                RkCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      RkTile(Icons.menu_book_outlined, size: 40, color: (_cls[i] != null && _sub[i] != null) ? Colors.green.shade600 : cs.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${_pairs[i]['class_label']}  |  ${_pairs[i]['subject_label']}', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          RkFact(Icons.list_alt_outlined, '${_pairs[i]['topics']} topics'),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    PickCard<int>(
                      label: 'Your class',
                      icon: Icons.class_outlined,
                      value: _cls[i],
                      items: [for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
                      onChanged: (v) => setState(() {
                        _cls[i] = v;
                        _sub[i] = null;
                      }),
                    ),
                    const SizedBox(height: 8),
                    PickCard<int>(
                      label: 'Your subject',
                      icon: Icons.menu_book_outlined,
                      value: _sub[i],
                      items: [
                        for (final s in _subjects)
                          if ((s['class_id'] as num).toInt() == _cls[i]) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}')),
                      ],
                      onChanged: _cls[i] == null ? null : (v) => setState(() => _sub[i] = v),
                    ),
                  ]),
                ),
            ],
          ]),
        ),
      ]),
    );
  }
}
