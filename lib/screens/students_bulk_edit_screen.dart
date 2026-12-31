import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Fill or update details of many students at once: parent phone, parent name, address, date of birth, gender.
/// Pick the details, type them in for any class, move between classes, then Save all once (all classes together).
/// Empty boxes never erase saved details. Admin and ICT officer. Every save is written to the activity log.
class StudentsBulkEditScreen extends ConsumerStatefulWidget {
  const StudentsBulkEditScreen({super.key});
  @override
  ConsumerState<StudentsBulkEditScreen> createState() => _StudentsBulkEditScreenState();
}

class _StudentsBulkEditScreenState extends ConsumerState<StudentsBulkEditScreen> {
  static const _fieldLabels = <String, String>{
    'parent_phone': 'Parent phone',
    'parent_name': 'Parent name',
    'address': 'Address',
    'dob': 'Date of birth',
    'gender': 'Gender',
  };

  final Set<String> _fields = {};
  List<Map<String, dynamic>> _classes = [];
  int? _classId;
  String _who = 'active'; // active (current), graduated (alumni), left, everyone
  String _sort = 'default';
  final Map<String, List<Map<String, dynamic>>> _loaded = {};
  final Map<int, int> _classOf = {};
  final Map<int, Map<String, String>> _edits = {};
  final Map<String, TextEditingController> _ctl = {};
  final TextEditingController _find = TextEditingController();
  bool _onlyEmpty = false;
  bool _loading = true;
  bool _loadingClass = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    _find.dispose();
    super.dispose();
  }

  Future<void> _loadClasses() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'students/bulk-edit/list') as Map);
      if (!mounted) return;
      setState(() {
        _classes = [for (final x in (d['classes'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : 'Could not load. Check your connection.';
        _loading = false;
      });
    }
  }

  String _key(int id) => '$_who|$id';

  Future<void> _openClass(int id) async {
    setState(() => _classId = id);
    final k = _key(id);
    if (_loaded.containsKey(k)) return;
    setState(() => _loadingClass = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'students/bulk-edit/list',
          query: {if (id == 0) 'all': 1 else 'class_id': id, 'who': _who}) as Map);
      final list = [for (final x in (d['students'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
      for (final s in list) {
        _classOf[(s['id'] as num).toInt()] = id;
      }
      if (!mounted) return;
      setState(() {
        _loaded[k] = list;
        _loadingClass = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingClass = false);
      _snack(e is ApiException ? e.message : 'Could not load the class.');
    }
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  int _count(Map<String, dynamic> c) {
    int n(String k) => (c[k] as num?)?.toInt() ?? 0;
    switch (_who) {
      case 'graduated':
        return n('n_graduated');
      case 'left':
        return n('n_left');
      case 'everyone':
        return n('n') + n('n_graduated') + n('n_left');
    }
    return n('n');
  }

  /// Numbers inside names count as numbers (JSS 2 comes before JSS 10).
  int _nat(String a, String b) {
    final ra = RegExp(r'\d+|\D+').allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
    final rb = RegExp(r'\d+|\D+').allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
    for (var i = 0; i < ra.length && i < rb.length; i++) {
      final x = ra[i], y = rb[i];
      final nx = int.tryParse(x), ny = int.tryParse(y);
      final c = (nx != null && ny != null) ? nx.compareTo(ny) : x.compareTo(y);
      if (c != 0) return c;
    }
    return ra.length.compareTo(rb.length);
  }

  List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> rows) {
    final how = _sort == 'default' ? (_classId == 0 ? 'class' : 'az') : _sort;
    int byName(Map<String, dynamic> a, Map<String, dynamic> b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase());
    int missing(Map<String, dynamic> s) => _fields.where((f) => _value(s, f).isEmpty).length;
    final out = [...rows];
    out.sort((a, b) {
      switch (how) {
        case 'za':
          return byName(b, a);
        case 'reg':
          return _nat('${a['reg_number']}', '${b['reg_number']}') != 0 ? _nat('${a['reg_number']}', '${b['reg_number']}') : byName(a, b);
        case 'class':
          {
            final c1 = _nat('${a['class_name'] ?? ''}', '${b['class_name'] ?? ''}');
            return c1 != 0 ? c1 : byName(a, b);
          }
        case 'gender':
          {
            final ga = _value(a, 'gender').isEmpty ? 'zzz' : _value(a, 'gender');
            final gb = _value(b, 'gender').isEmpty ? 'zzz' : _value(b, 'gender');
            final c2 = ga.compareTo(gb);
            return c2 != 0 ? c2 : byName(a, b);
          }
        case 'missing':
          {
            final c3 = missing(b).compareTo(missing(a));
            return c3 != 0 ? c3 : byName(a, b);
          }
      }
      return byName(a, b);
    });
    return out;
  }

  String _orig(Map<String, dynamic> s, String f) => '${s[f] ?? ''}';

  String _value(Map<String, dynamic> s, String f) {
    final id = (s['id'] as num).toInt();
    return _edits[id]?[f] ?? _orig(s, f);
  }

  void _setEdit(Map<String, dynamic> s, String f, String raw) {
    final id = (s['id'] as num).toInt();
    final v = raw.trim();
    setState(() {
      if (v.isEmpty || v == _orig(s, f)) {
        _edits[id]?.remove(f);
        if (_edits[id]?.isEmpty ?? false) _edits.remove(id);
      } else {
        (_edits[id] ??= {})[f] = v;
      }
    });
  }

  TextEditingController _controller(Map<String, dynamic> s, String f) {
    final id = (s['id'] as num).toInt();
    return _ctl.putIfAbsent('$id|$f', () => TextEditingController(text: _value(s, f)));
  }

  int get _pendingStudents => _edits.length;
  int get _pendingCells => _edits.values.fold<int>(0, (a, m) => a + m.length);

  Future<void> _pickDate(Map<String, dynamic> s) async {
    final cur = DateTime.tryParse(_value(s, 'dob'));
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: cur ?? DateTime(now.year - 10, 1, 1),
      firstDate: DateTime(1980),
      lastDate: now,
    );
    if (d == null) return;
    final txt = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    _controller(s, 'dob').text = txt;
    _setEdit(s, 'dob', txt);
  }

  Future<void> _save() async {
    if (_edits.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        'changes': {for (final e in _edits.entries) '${e.key}': Map<String, dynamic>.from(e.value)},
      };
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'students/bulk-edit/save', body: body) as Map);
      final errors = [for (final x in (d['errors'] as List? ?? const [])) '$x'];
      // show the saved values as the stored ones
      for (final entry in _edits.entries) {
        for (final list in _loaded.values) {
          for (final s in list) {
            if ((s['id'] as num).toInt() == entry.key) {
              entry.value.forEach((f, v) => s[f] = v);
            }
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (errors.isEmpty) {
          _edits.clear();
          for (final c in _ctl.values) {
            c.dispose();
          }
          _ctl.clear();
        }
      });
      final saved = (d['saved'] as num?)?.toInt() ?? 0;
      final cells = (d['fields'] as num?)?.toInt() ?? 0;
      if (errors.isEmpty) {
        _snack('$saved student${saved == 1 ? '' : 's'} saved ($cells detail${cells == 1 ? '' : 's'}).');
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('$saved saved, ${errors.length} not saved'),
            content: SingleChildScrollView(child: Text(errors.join('\n'))),
            actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(e is ApiException ? e.message : 'Could not save. Check your connection and try again. Your typing is still here.');
    }
  }

  Future<bool> _confirm(String title, String text, String yes) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(yes)),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _discard() async {
    if (!await _confirm('Discard?', 'Throw away everything you typed that is not saved?', 'Discard')) return;
    setState(() {
      _edits.clear();
      for (final c in _ctl.values) {
        c.dispose();
      }
      _ctl.clear();
    });
  }

  Widget _cell(Map<String, dynamic> s, String f) {
    final id = (s['id'] as num).toInt();
    final changed = _edits[id]?.containsKey(f) ?? false;
    final label = _fieldLabels[f] ?? f;
    final deco = InputDecoration(
      labelText: label,
      isDense: true,
      border: const OutlineInputBorder(),
      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: changed ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor, width: changed ? 2 : 1)),
      filled: changed,
      fillColor: changed ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.06) : null,
    );
    if (f == 'gender') {
      final v = _value(s, f);
      return DropdownButtonFormField<String>(
        value: (v == 'Male' || v == 'Female') ? v : '',
        decoration: deco,
        items: const [
          DropdownMenuItem(value: '', child: Text('')),
          DropdownMenuItem(value: 'Male', child: Text('Male')),
          DropdownMenuItem(value: 'Female', child: Text('Female')),
        ],
        onChanged: (x) => _setEdit(s, f, x ?? ''),
      );
    }
    if (f == 'dob') {
      return TextField(
        controller: _controller(s, f),
        readOnly: true,
        onTap: () => _pickDate(s),
        decoration: deco.copyWith(hintText: 'Tap to choose', suffixIcon: const Icon(Icons.calendar_today, size: 18)),
      );
    }
    return TextField(
      key: ValueKey('$id|$f'),
      controller: _controller(s, f),
      keyboardType: f == 'parent_phone' ? TextInputType.phone : TextInputType.text,
      textCapitalization: f == 'parent_phone' ? TextCapitalization.none : TextCapitalization.words,
      decoration: deco,
      onChanged: (t) => _setEdit(s, f, t),
    );
  }

  Widget _studentCard(Map<String, dynamic> s) {
    final cs = Theme.of(context).colorScheme;
    final order = ['parent_phone', 'parent_name', 'address', 'dob', 'gender'].where(_fields.contains).toList();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            PersonAvatar(name: '${s['name']}', radius: 24, studentId: (s['id'] as num).toInt()),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                if ('${s['reg_number']}'.isNotEmpty || _classId == 0 || '${s['status'] ?? 'active'}' != 'active')
                  Text(
                    [
                      if ('${s['reg_number']}'.isNotEmpty) '${s['reg_number']}',
                      if (_classId == 0 && '${s['class_name'] ?? ''}'.isNotEmpty) '${s['class_name']}',
                      if ('${s['status']}' == 'graduated') 'Alumni',
                      if ('${s['status']}' == 'left') 'Left',
                    ].join(' · '),
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
              ]),
            ),
          ]),
          for (final f in order) Padding(padding: const EdgeInsets.only(top: 10), child: _cell(s, f)),
        ]),
      ),
    );
  }

  Widget _body() {
    final cs = Theme.of(context).colorScheme;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ListView(padding: const EdgeInsets.all(16), children: [ErrorBox(_error!)]);
    final q = _find.text.trim().toLowerCase();
    final list = _classId == null ? <Map<String, dynamic>>[] : (_loaded[_key(_classId!)] ?? <Map<String, dynamic>>[]);
    final shown = _sorted(list.where((s) {
      if (q.isNotEmpty && !('${s['name']} ${s['reg_number']}'.toLowerCase().contains(q))) return false;
      if (_onlyEmpty && !_fields.any((f) => _value(s, f).isEmpty)) return false;
      return true;
    }).toList());
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
      Text('1. What do you want to fill?', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in _fieldLabels.entries)
          FilterChip(
            label: Text(e.value),
            selected: _fields.contains(e.key),
            onSelected: (on) => setState(() {
              if (on) {
                _fields.add(e.key);
              } else {
                _fields.remove(e.key);
              }
            }),
          ),
      ]),
      const SizedBox(height: 14),
      Text('2. Who and which class?', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        value: _who,
        isExpanded: true,
        decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true, labelText: 'Students'),
        items: const [
          DropdownMenuItem(value: 'active', child: Text('Current students')),
          DropdownMenuItem(value: 'graduated', child: Text('Alumni (graduated)')),
          DropdownMenuItem(value: 'left', child: Text('Left students')),
          DropdownMenuItem(value: 'everyone', child: Text('Everyone')),
        ],
        onChanged: (v) {
          if (v == null || v == _who) return;
          setState(() => _who = v);
          if (_classId != null) _openClass(_classId!);
        },
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<int>(
        value: _classId,
        isExpanded: true,
        decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true, labelText: 'Class'),
        items: [
          DropdownMenuItem<int>(value: 0, child: Text('All classes (${_classes.fold<int>(0, (a, c) => a + _count(c))})')),
          for (final c in _classes) DropdownMenuItem<int>(value: (c['id'] as num).toInt(), child: Text('${c['name']} (${_count(c)})')),
        ],
        onChanged: (v) {
          if (v != null) _openClass(v);
        },
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        value: _sort,
        isExpanded: true,
        decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true, labelText: 'Sort by'),
        items: const [
          DropdownMenuItem(value: 'default', child: Text('Default')),
          DropdownMenuItem(value: 'az', child: Text('Name A to Z')),
          DropdownMenuItem(value: 'za', child: Text('Name Z to A')),
          DropdownMenuItem(value: 'class', child: Text('Class')),
          DropdownMenuItem(value: 'gender', child: Text('Gender')),
          DropdownMenuItem(value: 'missing', child: Text('Most details missing first')),
          DropdownMenuItem(value: 'reg', child: Text('Reg number')),
        ],
        onChanged: (v) => setState(() => _sort = v ?? 'default'),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _find,
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Find a student'),
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(width: 8),
        FilterChip(label: const Text('Only empty'), selected: _onlyEmpty, onSelected: (v) => setState(() => _onlyEmpty = v)),
      ]),
      const SizedBox(height: 14),
      if (_fields.isEmpty || _classId == null)
        Padding(padding: const EdgeInsets.all(12), child: Text('Tick at least one detail and choose a class.', style: TextStyle(color: cs.onSurfaceVariant)))
      else if (_loadingClass)
        const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
      else if (shown.isEmpty)
        Padding(padding: const EdgeInsets.all(12), child: Text('No students to show.', style: TextStyle(color: cs.onSurfaceVariant)))
      else
        for (final s in shown) _studentCard(s),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: _edits.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _confirm('Leave without saving?', 'You have $_pendingStudents student${_pendingStudents == 1 ? '' : 's'} not saved yet.', 'Leave');
        if (leave && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Bulk edit students')),
        body: _body(),
        bottomNavigationBar: _edits.isEmpty
            ? null
            : Material(
                color: cs.primary,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Row(children: [
                      Expanded(
                        child: Text('$_pendingStudents student${_pendingStudents == 1 ? '' : 's'}, $_pendingCells detail${_pendingCells == 1 ? '' : 's'} not saved',
                            style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w700)),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: cs.onPrimary),
                        onPressed: _saving ? null : _discard,
                        child: const Text('Discard'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 48), backgroundColor: cs.onPrimary, foregroundColor: cs.primary),
                        onPressed: _saving ? null : _save,
                        child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save all'),
                      ),
                    ]),
                  ),
                ),
              ),
      ),
    );
  }
}
