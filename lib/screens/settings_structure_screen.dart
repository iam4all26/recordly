import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart';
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

  Future<bool> _confirm(String title, String text, String action) => rkConfirm(context,
      title: title, text: text, action: action, icon: Icons.delete_outline, danger: true);

  Future<T?> _sheet<T>(Widget child) => showAppSheet<T>(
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
      floatingActionButton: (_loading || _error != null || action == null)
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : action,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              icon: const Icon(Icons.add),
              label: Text(_fabLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
      body: Column(children: [
        const RkHeader('Classes and subjects', subtitle: 'Sections, classes and what each class studies'),
        if (!_loading && _error == null)
          RkPillTabs(labels: const ['Sections', 'Classes', 'Subjects'], index: _tabs.index, onChanged: (i) => _tabs.animateTo(i)),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator(minHeight: 3)),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ListView(padding: const EdgeInsets.all(16), children: [
                      ErrorBox(_error!),
                      const SizedBox(height: 12),
                      OutlinedButton(onPressed: _load, child: const Text('Try again')),
                    ])
                  : TabBarView(
                      controller: _tabs,
                      children: [_sectionsTab(), _classesTab(), _subjectsTab()],
                    ),
        ),
      ]),
    );
  }

  Widget _empty(IconData icon, String text) => ListView(children: [RkEmpty(text, icon: icon)]);

  Widget _menuBtn(List<PopupMenuItem<String>> items, ValueChanged<String> onSelected) => PopupMenuButton<String>(
        enabled: !_busy,
        shape: rkMenuShape(),
        onSelected: onSelected,
        itemBuilder: (_) => items,
      );

  Widget _sectionsTab() {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    if (_sections.isEmpty) {
      return _empty(Icons.layers_outlined, 'No sections yet. Sections are school levels such as Nursery, Primary or JSS.');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          for (var i = 0; i < _sections.length; i++)
            RkCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
              child: Row(children: [
                RkTile(Icons.layers_outlined, color: accentAt(i)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_sections[i]['name'].toString(), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                    if ((_sections[i]['description'] ?? '').toString().isNotEmpty)
                      Text(_sections[i]['description'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    const SizedBox(height: 4),
                    RkFact(Icons.class_outlined, '${_sections[i]['class_count']} class(es)', color: accentAt(i)),
                  ]),
                ),
                _menuBtn([
                  rkMenuItem(context, 'edit', Icons.edit_outlined, 'Edit'),
                  rkMenuItem(context, 'delete', Icons.delete_outline, 'Delete', danger: true),
                ], (v) => v == 'edit' ? _sectionForm(_sections[i]) : _remove('section', _sections[i])),
              ]),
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
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          PickCard<int>(
            label: 'Section',
            icon: Icons.layers_outlined,
            value: _filterSection ?? 0,
            items: [
              const DropdownMenuItem(value: 0, child: Text('All sections')),
              for (final s in _sections) DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString())),
            ],
            onChanged: (v) => setState(() => _filterSection = (v == null || v == 0) ? null : v),
          ),
          const SizedBox(height: 12),
          if (shown.isEmpty) const RkEmpty('No classes here yet.', icon: Icons.class_outlined),
          for (var i = 0; i < shown.length; i++)
            RkCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
              child: Row(children: [
                RkTile(Icons.class_outlined, color: accentAt(i + 1)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text(shown[i]['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16))),
                      const SizedBox(width: 8),
                      RkPill(_sectionName(shown[i]['section_id']), accentAt(i + 1)),
                    ]),
                    const SizedBox(height: 6),
                    Wrap(spacing: 14, runSpacing: 4, children: [
                      RkFact(Icons.people_outline, '${shown[i]['student_count']} students'),
                      RkFact(Icons.menu_book_outlined, '${shown[i]['subject_count']} subjects'),
                    ]),
                    const SizedBox(height: 4),
                    RkFact(Icons.person_outline, '${shown[i]['teacher_name'] ?? 'No class teacher'}',
                        color: shown[i]['teacher_name'] == null ? cs.onSurfaceVariant : cs.primary),
                  ]),
                ),
                _menuBtn([
                  rkMenuItem(context, 'edit', Icons.edit_outlined, 'Edit'),
                  rkMenuItem(context, 'subjects', Icons.menu_book_outlined, 'View subjects'),
                  rkMenuItem(context, 'delete', Icons.delete_outline, 'Delete', danger: true),
                ], (v) {
                  if (v == 'edit') _classForm(shown[i]);
                  if (v == 'subjects') {
                    setState(() {
                      _subjectClass = shown[i]['id'] as int;
                      _tabs.animateTo(2);
                    });
                    _loadSubjects();
                  }
                  if (v == 'delete') _remove('class', shown[i]);
                }),
              ]),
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
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          PickCard<int>(
            label: 'Class',
            icon: Icons.class_outlined,
            hint: 'Choose a class',
            value: _subjectClass,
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
          const SizedBox(height: 12),
          if (_subjectClass == null)
            const RkEmpty('Choose a class to see its subjects.', icon: Icons.menu_book_outlined)
          else if (_loadingSubjects)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_subjects.isEmpty)
            const RkEmpty('No subjects yet. Tap Add subjects.', icon: Icons.menu_book_outlined)
          else ...[
            RkInfo('${_subjects.length} subject${_subjects.length == 1 ? '' : 's'} in this class', icon: Icons.menu_book_outlined),
            const SizedBox(height: 12),
            for (var i = 0; i < _subjects.length; i++)
              RkCard(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                margin: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  RkTile(Icons.menu_book_outlined, color: accentAt(i + 2), size: 40),
                  const SizedBox(width: 12),
                  Expanded(child: Text(_subjects[i]['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                  _menuBtn([
                    rkMenuItem(context, 'rename', Icons.edit_outlined, 'Rename'),
                    rkMenuItem(context, 'delete', Icons.delete_outline, 'Delete', danger: true),
                  ], (v) => v == 'rename' ? _renameSubject(_subjects[i]) : _remove('subject', _subjects[i])),
                ]),
              ),
          ],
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
    final edit = widget.section != null;
    final what = widget.subject ? 'subject' : 'section';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          RkSheetTop(widget.subject ? Icons.menu_book_outlined : Icons.layers_outlined,
              widget.subject ? 'Rename subject' : (edit ? 'Edit section' : 'Add section')),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: rkDeco(context, '${widget.subject ? 'Subject' : 'Section'} name',
                widget.subject ? Icons.menu_book_outlined : Icons.layers_outlined,
                hint: widget.subject ? null : 'Nursery, Primary, JSS'),
          ),
          if (!widget.subject) ...[
            const SizedBox(height: 12),
            TextField(controller: _desc, decoration: rkDeco(context, 'Description (optional)', Icons.notes_outlined)),
          ],
          if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
          const SizedBox(height: 20),
          RkButton(edit || widget.subject ? 'Save $what' : 'Add section', icon: Icons.check, onPressed: _save),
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
      padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          RkSheetTop(Icons.class_outlined, edit ? 'Edit class' : 'Add class'),
          PickCard<int>(
            label: 'Section',
            icon: Icons.layers_outlined,
            value: _section,
            items: [for (final s in widget.sections) DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))],
            onChanged: (v) => setState(() => _section = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: rkDeco(context, 'Class name', Icons.class_outlined, hint: _several ? 'Primary 1' : 'Primary 1A'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          PickCard<int>(
            label: 'Class teacher (optional)',
            icon: Icons.person_outline,
            value: _teacher,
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
                decoration: rkDeco(context, 'Arms', Icons.call_split, hint: 'A, B, C'),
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
          if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
          const SizedBox(height: 20),
          RkButton(edit ? 'Save changes' : 'Add class', icon: Icons.check, onPressed: _save),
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
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: const RkSheetTop(Icons.menu_book_outlined, 'Add subjects'),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: [
              TextField(
                controller: _text,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.words,
                decoration: rkDeco(context, 'Subjects', Icons.menu_book_outlined,
                    hint: 'Mathematics, English, Science',
                    helper: 'Separate with commas or new lines. A subject a class already has is skipped.'),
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
              if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
              const SizedBox(height: 12),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: RkButton('Add subjects', icon: Icons.check, onPressed: _save),
          ),
        ]),
      ),
    );
  }
}
