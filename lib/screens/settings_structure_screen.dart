import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Sections, classes and subjects in one screen with three tabs. Admin only.
class SettingsStructureScreen extends ConsumerStatefulWidget {
  const SettingsStructureScreen({super.key});

  @override
  ConsumerState<SettingsStructureScreen> createState() => _SettingsStructureScreenState();
}

class _SettingsStructureScreenState extends ConsumerState<SettingsStructureScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _sections = [];
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _teachers = [];

  // Classes tab filter and Subjects tab state
  int? _filterSection;
  int? _subjectClass;
  List<Map<String, dynamic>> _subjects = [];
  bool _loadingSubjects = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this)..addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Map<String, dynamic> _asMap(dynamic v) => Map<String, dynamic>.from(v as Map);
  List<Map<String, dynamic>> _list(dynamic v) =>
      ((v as List?) ?? const []).map((e) => _asMap(e)).toList();

  void _apply(dynamic d) {
    final m = _asMap(d);
    _sections = _list(m['sections']);
    _classes = _list(m['classes']);
    _teachers = _list(m['teachers']);
    if (_filterSection != null && !_sections.any((s) => s['id'] == _filterSection)) _filterSection = null;
    if (_subjectClass != null && !_classes.any((c) => c['id'] == _subjectClass)) {
      _subjectClass = null;
      _subjects = [];
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'academics/structure');
      if (!mounted) return;
      setState(() {
        _apply(d);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  /// A change that returns the fresh structure.
  Future<bool> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', path, body: body);
      if (!mounted) return false;
      setState(() {
        _apply(d);
        _busy = false;
      });
      final msg = _asMap(d)['message'];
      if (msg != null) _snack(msg.toString());
      if (_subjectClass != null) _loadSubjects();
      return true;
    } on ApiException catch (e) {
      if (!mounted) return false;
      setState(() => _busy = false);
      _snack(e.message);
      return false;
    }
  }

  Future<void> _loadSubjects() async {
    final id = _subjectClass;
    if (id == null) return;
    setState(() => _loadingSubjects = true);
    try {
      final d = await ref
          .read(appProvider.notifier)
          .authed('GET', 'academics/subjects', query: {'class_id': id});
      if (!mounted) return;
      setState(() {
        _subjects = _list(_asMap(d)['subjects']);
        _loadingSubjects = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadingSubjects = false);
      _snack(e.message);
    }
  }

  Future<bool> _confirm(String title, String text, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return r == true;
  }

  Future<T?> _sheet<T>(Widget child) => showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => child,
      );

  Future<void> _remove(String kind, Map<String, dynamic> item) async {
    final ok = await _confirm('Delete $kind?', '${item['name']} will be deleted.', 'Delete');
    if (!ok) return;
    if (kind == 'subject') {
      setState(() => _busy = true);
      try {
        final d = await ref
            .read(appProvider.notifier)
            .authed('POST', 'academics/remove', body: {'kind': kind, 'id': item['id']});
        if (!mounted) return;
        setState(() {
          _subjects = _list(_asMap(d)['subjects']);
          _busy = false;
        });
        _snack('Subject deleted.');
        _load();
      } on ApiException catch (e) {
        if (!mounted) return;
        setState(() => _busy = false);
        _snack(e.message);
      }
      return;
    }
    await _post('academics/remove', {'kind': kind, 'id': item['id']});
  }

  Future<void> _sectionForm([Map<String, dynamic>? s]) async {
    final r = await _sheet<Map<String, String>>(_SectionForm(section: s));
    if (r == null) return;
    await _post('academics/section', {if (s != null) 'id': s['id'], ...r});
  }

  Future<void> _classForm([Map<String, dynamic>? c]) async {
    if (_sections.isEmpty) {
      _snack('Add a section first.');
      return;
    }
    final r = await _sheet<Map<String, dynamic>>(_ClassForm(
      sections: _sections,
      teachers: _teachers,
      cls: c,
      defaultSection: _filterSection,
    ));
    if (r == null) return;
    await _post('academics/class', {if (c != null) 'id': c['id'], ...r});
  }

  Future<void> _addSubjects() async {
    if (_classes.isEmpty) {
      _snack('Add a class first.');
      return;
    }
    final r = await _sheet<Map<String, dynamic>>(_SubjectsForm(
      sections: _sections,
      classes: _classes,
      selected: _subjectClass,
    ));
    if (r == null) return;
    await _post('academics/subjects', r);
  }

  Future<void> _renameSubject(Map<String, dynamic> s) async {
    final r = await _sheet<Map<String, String>>(_SectionForm(section: {'name': s['name']}, subject: true));
    if (r == null) return;
    setState(() => _busy = true);
    try {
      final d = await ref
          .read(appProvider.notifier)
          .authed('POST', 'academics/subject', body: {'id': s['id'], 'name': r['name']});
      if (!mounted) return;
      setState(() {
        _subjects = _list(_asMap(d)['subjects']);
        _busy = false;
      });
      _snack('Subject renamed.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    }
  }

  String _sectionName(dynamic id) {
    for (final s in _sections) {
      if (s['id'] == id) return s['name'].toString();
    }
    return 'No section';
  }

  VoidCallback? get _fabAction {
    switch (_tabs.index) {
      case 0:
        return _sectionForm;
      case 1:
        return _classForm;
      default:
        return _subjectClass == null ? null : _addSubjects;
    }
  }

  String get _fabLabel => ['Add section', 'Add class', 'Add subjects'][_tabs.index];

  @override
  Widget build(BuildContext context) {
    final action = _fabAction;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Classes and subjects'),
        bottom: TabBar(controller: _tabs, tabs: const [
          Tab(text: 'Sections'),
          Tab(text: 'Classes'),
          Tab(text: 'Subjects'),
        ]),
      ),
      floatingActionButton: (_loading || _error != null || action == null)
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : action,
              icon: const Icon(Icons.add),
              label: Text(_fabLabel),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    ErrorBox(_error!),
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: _load, child: const Text('Try again')),
                  ]),
                )
              : Column(children: [
                  if (_busy) const LinearProgressIndicator(minHeight: 3),
                  Expanded(
                    child: TabBarView(
                      controller: _tabs,
                      children: [_sectionsTab(), _classesTab(), _subjectsTab()],
                    ),
                  ),
                ]),
    );
  }

  Widget _empty(String text) => ListView(children: [
        Padding(padding: const EdgeInsets.all(40), child: Center(child: Text(text, textAlign: TextAlign.center)))
      ]);

  Widget _sectionsTab() {
    final t = Theme.of(context).textTheme;
    if (_sections.isEmpty) return _empty('No sections yet. Sections are school levels such as Nursery, Primary or JSS.');
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          for (var i = 0; i < _sections.length; i++)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                leading: AccentIcon(Icons.layers, color: accentAt(i)),
                title: Text(_sections[i]['name'].toString(),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  [
                    '${_sections[i]['class_count']} class(es)',
                    if ((_sections[i]['description'] ?? '').toString().isNotEmpty)
                      _sections[i]['description'].toString(),
                  ].join(' - '),
                  style: t.bodySmall,
                ),
                trailing: PopupMenuButton<String>(
                  enabled: !_busy,
                  onSelected: (v) => v == 'edit' ? _sectionForm(_sections[i]) : _remove('section', _sections[i]),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _classesTab() {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final shown = _classes.where((c) => _filterSection == null || c['section_id'] == _filterSection).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          PickField<int>(
            value: _filterSection ?? 0,
            decoration: const InputDecoration(labelText: 'Section'),
            items: [
              const DropdownMenuItem(value: 0, child: Text('All sections')),
              for (final s in _sections) DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString())),
            ],
            onChanged: (v) => setState(() => _filterSection = (v == null || v == 0) ? null : v),
          ),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No classes here yet.'))),
          for (var i = 0; i < shown.length; i++)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                leading: AccentIcon(Icons.class_, color: accentAt(i + 1)),
                title: Text(shown[i]['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${_sectionName(shown[i]['section_id'])} - ${shown[i]['student_count']} students - ${shown[i]['subject_count']} subjects\n'
                  '${shown[i]['teacher_name'] ?? 'No class teacher'}',
                  style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                isThreeLine: true,
                trailing: PopupMenuButton<String>(
                  enabled: !_busy,
                  onSelected: (v) {
                    if (v == 'edit') _classForm(shown[i]);
                    if (v == 'subjects') {
                      setState(() {
                        _subjectClass = shown[i]['id'] as int;
                        _tabs.animateTo(2);
                      });
                      _loadSubjects();
                    }
                    if (v == 'delete') _remove('class', shown[i]);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'subjects', child: Text('View subjects')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _subjectsTab() {
    return RefreshIndicator(
      onRefresh: () async {
        await _load();
        await _loadSubjects();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          PickField<int>(
            value: _subjectClass,
            decoration: const InputDecoration(labelText: 'Class'),
            items: [
              for (final c in _classes)
                DropdownMenuItem(value: c['id'] as int, child: Text('${_sectionName(c['section_id'])} - ${c['name']}')),
            ],
            onChanged: (v) {
              setState(() {
                _subjectClass = v;
                _subjects = [];
              });
              _loadSubjects();
            },
          ),
          const SizedBox(height: 8),
          if (_subjectClass == null)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Choose a class to see its subjects.')))
          else if (_loadingSubjects)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_subjects.isEmpty)
            const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('No subjects yet. Tap Add subjects.', textAlign: TextAlign.center)))
          else
            for (var i = 0; i < _subjects.length; i++)
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(14, 0, 4, 0),
                  leading: AccentIcon(Icons.menu_book, color: accentAt(i + 2), size: 38),
                  title: Text(_subjects[i]['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: PopupMenuButton<String>(
                    enabled: !_busy,
                    onSelected: (v) => v == 'rename' ? _renameSubject(_subjects[i]) : _remove('subject', _subjects[i]),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'rename', child: Text('Rename')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// Name (and description) form. Used for sections, and for renaming a subject.
class _SectionForm extends StatefulWidget {
  final Map<String, dynamic>? section;
  final bool subject;
  const _SectionForm({this.section, this.subject = false});

  @override
  State<_SectionForm> createState() => _SectionFormState();
}

class _SectionFormState extends State<_SectionForm> {
  late final TextEditingController _name =
      TextEditingController(text: widget.section?['name']?.toString() ?? '');
  late final TextEditingController _desc =
      TextEditingController(text: widget.section?['description']?.toString() ?? '');
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) return setState(() => _problem = 'Enter the name.');
    Navigator.pop(context, {
      'name': _name.text.trim(),
      if (!widget.subject) 'description': _desc.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final edit = widget.section != null;
    final what = widget.subject ? 'subject' : 'section';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.subject ? 'Rename subject' : (edit ? 'Edit section' : 'Add section'),
              style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
                labelText: '${widget.subject ? 'Subject' : 'Section'} name',
                hintText: widget.subject ? null : 'Nursery, Primary, JSS'),
          ),
          if (!widget.subject) ...[
            const SizedBox(height: 12),
            TextField(controller: _desc, decoration: const InputDecoration(labelText: 'Description (optional)')),
          ],
          if (_problem != null) ...[const SizedBox(height: 10), ErrorBox(_problem!)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(edit || widget.subject ? 'Save $what' : 'Add section')),
        ]),
      ),
    );
  }
}

class _ClassForm extends StatefulWidget {
  final List<Map<String, dynamic>> sections;
  final List<Map<String, dynamic>> teachers;
  final Map<String, dynamic>? cls;
  final int? defaultSection;
  const _ClassForm({required this.sections, required this.teachers, this.cls, this.defaultSection});

  @override
  State<_ClassForm> createState() => _ClassFormState();
}

class _ClassFormState extends State<_ClassForm> {
  late final TextEditingController _name = TextEditingController(text: widget.cls?['name']?.toString() ?? '');
  final _arms = TextEditingController();
  int? _section;
  int _teacher = 0;
  bool _several = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _section = (widget.cls?['section_id'] as int?) ?? widget.defaultSection;
    _teacher = (widget.cls?['teacher_id'] as int?) ?? 0;
  }

  @override
  void dispose() {
    _name.dispose();
    _arms.dispose();
    super.dispose();
  }

  void _save() {
    if (_section == null) return setState(() => _problem = 'Choose a section.');
    if (_name.text.trim().isEmpty) return setState(() => _problem = 'Enter the class name.');
    final arms = _arms.text.split(RegExp(r'[,\s]+')).where((e) => e.isNotEmpty).toList();
    if (widget.cls == null && _several && arms.isEmpty) {
      return setState(() => _problem = 'Enter the arms, for example A, B, C.');
    }
    Navigator.pop(context, {
      'section_id': _section,
      'name': _name.text.trim(),
      'teacher_id': _teacher == 0 ? null : _teacher,
      if (widget.cls == null && _several) 'arms': arms,
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final edit = widget.cls != null;
    final arms = _arms.text.split(RegExp(r'[,\s]+')).where((e) => e.isNotEmpty).toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(edit ? 'Edit class' : 'Add class', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          PickField<int>(
            value: _section,
            decoration: const InputDecoration(labelText: 'Section'),
            items: [for (final s in widget.sections) DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))],
            onChanged: (v) => setState(() => _section = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
                labelText: 'Class name', hintText: _several ? 'Primary 1' : 'Primary 1A'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          PickField<int>(
            value: _teacher,
            decoration: const InputDecoration(labelText: 'Class teacher (optional)'),
            items: [
              const DropdownMenuItem(value: 0, child: Text('No class teacher')),
              for (final tc in widget.teachers) DropdownMenuItem(value: tc['id'] as int, child: Text(tc['name'].toString())),
            ],
            onChanged: (v) => setState(() => _teacher = v ?? 0),
          ),
          if (!edit) ...[
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Create several arms'),
              subtitle: const Text('For example Primary 1 A, Primary 1 B'),
              value: _several,
              onChanged: (v) => setState(() => _several = v),
            ),
            if (_several) ...[
              TextField(
                controller: _arms,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Arms', hintText: 'A, B, C'),
                onChanged: (_) => setState(() {}),
              ),
              if (arms.isNotEmpty && _name.text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Will create: ${arms.map((a) => '${_name.text.trim()} $a').join(', ')}',
                      style: t.bodySmall),
                ),
            ],
          ],
          if (_problem != null) ...[const SizedBox(height: 10), ErrorBox(_problem!)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(edit ? 'Save changes' : 'Add')),
        ]),
      ),
    );
  }
}

class _SubjectsForm extends StatefulWidget {
  final List<Map<String, dynamic>> sections;
  final List<Map<String, dynamic>> classes;
  final int? selected;
  const _SubjectsForm({required this.sections, required this.classes, this.selected});

  @override
  State<_SubjectsForm> createState() => _SubjectsFormState();
}

class _SubjectsFormState extends State<_SubjectsForm> {
  final _text = TextEditingController();
  final Set<int> _picked = {};
  String? _problem;

  @override
  void initState() {
    super.initState();
    if (widget.selected != null) _picked.add(widget.selected!);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _toggleSection(int? sectionId, bool on) {
    setState(() {
      for (final c in widget.classes) {
        if (c['section_id'] == sectionId) {
          on ? _picked.add(c['id'] as int) : _picked.remove(c['id'] as int);
        }
      }
    });
  }

  bool _allIn(int? sectionId) {
    final ids = widget.classes.where((c) => c['section_id'] == sectionId).map((c) => c['id'] as int);
    return ids.isNotEmpty && ids.every(_picked.contains);
  }

  void _save() {
    if (_picked.isEmpty) return setState(() => _problem = 'Choose at least one class.');
    if (_text.text.trim().isEmpty) return setState(() => _problem = 'Enter the subjects.');
    Navigator.pop(context, {'class_ids': _picked.toList(), 'subjects': _text.text});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final groups = <int?>[...widget.sections.map((s) => s['id'] as int)];
    if (widget.classes.any((c) => c['section_id'] == null)) groups.add(null);
    String nameOf(int? id) {
      for (final s in widget.sections) {
        if (s['id'] == id) return s['name'].toString();
      }
      return 'No section';
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text('Add subjects', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: [
              TextField(
                controller: _text,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Subjects',
                  hintText: 'Mathematics, English, Science',
                  helperText: 'Separate with commas or new lines. A subject a class already has is skipped.',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 16),
              Text('Add to these classes (${_picked.length} chosen)',
                  style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              for (final g in groups) ...[
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: Text(nameOf(g), style: const TextStyle(fontWeight: FontWeight.w700))),
                  TextButton(
                    onPressed: () => _toggleSection(g, !_allIn(g)),
                    child: Text(_allIn(g) ? 'Clear all' : 'Select all'),
                  ),
                ]),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final c in widget.classes.where((c) => c['section_id'] == g))
                    FilterChip(
                      label: Text(c['name'].toString()),
                      selected: _picked.contains(c['id']),
                      onSelected: (on) => setState(() => on ? _picked.add(c['id'] as int) : _picked.remove(c['id'] as int)),
                    ),
                ]),
              ],
              if (_problem != null) ...[const SizedBox(height: 10), ErrorBox(_problem!)],
              const SizedBox(height: 12),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: FilledButton(onPressed: _save, child: const Text('Add subjects')),
          ),
        ]),
      ),
    );
  }
}
