import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'promote_students_screen.dart';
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
      _sel.clear();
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
    final msg = await showAppSheet<String>(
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
    final msg = await showAppSheet<String>(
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
      final saved = await saveDownload(
        dialogTitle: 'Save student list',
        fileName: name,
        allowedExtensions: const ['csv'],
        bytes: utf8.encode('${d['csv']}'),
      );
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

  // ---------- redesign ----------
  final Set<int> _sel = {};
  bool get _selecting => _sel.isNotEmpty;

  int _idOf(Map<String, dynamic> s) => (s['id'] as num).toInt();

  void _toggle(Map<String, dynamic> s) {
    final id = _idOf(s);
    setState(() => _sel.contains(id) ? _sel.remove(id) : _sel.add(id));
  }

  Future<void> _trashSelected() async {
    final n = _sel.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Move to trash?'),
        content: Text('$n student${n == 1 ? '' : 's'} will be moved to trash. Nothing is erased, but they will no longer appear in lists.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Move to trash')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final d = await _ctrl.authed('POST', 'students/trash', body: {'ids': _sel.toList()});
      _snack((d is Map ? d['message'] : null)?.toString() ?? 'Moved to trash.');
      setState(_sel.clear);
      _load();
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not move them. Check your connection.');
    }
  }

  String _csvCell(Object? v) {
    final t = '${v ?? ''}'.replaceAll('"', '""');
    return t.contains(',') || t.contains('"') || t.contains('\n') ? '"$t"' : t;
  }

  Future<void> _exportSelected() async {
    final rows = _students.where((s) => _sel.contains(_idOf(s))).toList();
    final b = StringBuffer('Name,Reg number,Gender,Type,Class\n');
    for (final r in rows) {
      b.writeln([r['name'], r['reg_number'], r['gender'], r['student_type'], r['class_name']].map(_csvCell).join(','));
    }
    try {
      await saveDownload(
        dialogTitle: 'Save selected students',
        fileName: 'selected-students.csv',
        allowedExtensions: const ['csv'],
        bytes: utf8.encode(b.toString()),
      );
    } catch (_) {
      _snack('The file could not be saved.');
    }
  }

  String _filter = 'all'; // all | male | female | scholarship
  String _sort = 'name'; // name | name_desc | reg

  bool _isMale(Map<String, dynamic> s) => '${s['gender'] ?? ''}'.toLowerCase().startsWith('m');
  bool _isFemale(Map<String, dynamic> s) => '${s['gender'] ?? ''}'.toLowerCase().startsWith('f');
  bool _isScholar(Map<String, dynamic> s) => s['student_type'] == 'scholarship';

  List<Map<String, dynamic>> get _visible {
    final l = _students.where((s) {
      switch (_filter) {
        case 'male':
          return _isMale(s);
        case 'female':
          return _isFemale(s);
        case 'scholarship':
          return _isScholar(s);
      }
      return true;
    }).toList();
    int byName(Map<String, dynamic> a, Map<String, dynamic> b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase());
    if (_sort == 'name_desc') {
      l.sort((a, b) => byName(b, a));
    } else if (_sort == 'reg') {
      l.sort((a, b) => '${a['reg_number']}'.compareTo('${b['reg_number']}'));
    } else {
      l.sort(byName);
    }
    return l;
  }

  String _initials(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  Widget _header(BuildContext context) {
    return CurvedHeader(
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
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Manage Students', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('View, add, import and organize students', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            if (!_booting)
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (v) async {
                  if (v == 'export') {
                    _export();
                  } else {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StudentsRecordsScreen()));
                    if (mounted) _load();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'export', child: Text('Export CSV')),
                  PopupMenuItem(value: 'records', child: Text('Graduate and exit')),
                ],
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.groups_2_outlined, color: Colors.white),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _stat(BuildContext context, IconData icon, Color color, int n, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 4),
          Text('$n', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }

  Widget _selector(BuildContext context, IconData icon, Widget field) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(children: [
        ColorTile(icon, color: cs.primary, size: 34),
        const SizedBox(width: 8),
        Expanded(child: field),
      ]),
    );
  }

  static const _plain = InputBorder.none;

  Widget _actionTile(BuildContext context, IconData icon, String l1, String l2, VoidCallback? onTap) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              Icon(icon, color: cs.primary, size: 28),
              const SizedBox(height: 6),
              Text('$l1\n$l2', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, height: 1.2)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _studentRow(BuildContext context, Map<String, dynamic> s) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final reg = '${s['reg_number'] ?? ''}';
    final male = _isMale(s), female = _isFemale(s);
    final picked = _sel.contains(_idOf(s));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: picked ? cs.primary.withValues(alpha: 0.08) : cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: picked ? cs.primary : cs.outlineVariant.withValues(alpha: 0.5), width: picked ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _selecting ? () => _toggle(s) : () => _open(s),
        onLongPress: () => _toggle(s),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 2, 10),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: picked ? cs.primary : cs.primary.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: picked
                  ? Icon(Icons.check, color: cs.onPrimary)
                  : Text(_initials('${s['name']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 3),
                Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (reg.isNotEmpty)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.badge_outlined, size: 15, color: cs.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(reg, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ]),
                  if (_query.isNotEmpty) Text('${s['class_name']}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  if (male || female)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(male ? Icons.male : Icons.female, size: 16, color: male ? Colors.blue.shade600 : Colors.pink.shade400),
                      const SizedBox(width: 2),
                      Text(male ? 'Male' : 'Female', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ]),
                ]),
              ]),
            ),
            if (_isScholar(s))
              Container(
                margin: const EdgeInsets.only(right: 2),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.school_outlined, size: 14, color: Colors.green.shade700),
                  const SizedBox(width: 3),
                  Text('Scholarship', style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.w700, fontSize: 11)),
                ]),
              ),
            if (_selecting)
              const SizedBox(width: 12)
            else
              PopupMenuButton<String>(
                onSelected: (v) => v == 'edit' ? _edit(s) : (v == 'select' ? _toggle(s) : _open(s)),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'view', child: Text('View profile')),
                  PopupMenuItem(value: 'edit', child: Text('Edit details')),
                  PopupMenuItem(value: 'select', child: Text('Select')),
                ],
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final viewingOld = _sessionId != null && _sessionId != _currentSessionId;
    final visible = _visible;
    final canSplit = _query.isEmpty && _sessionId == _currentSessionId && _classes.isNotEmpty && _students.isNotEmpty;
    const sortLabels = {'name': 'Name (A - Z)', 'name_desc': 'Name (Z - A)', 'reg': 'Reg. number'};
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_sel.clear);
      },
      child: Scaffold(
      body: _booting
          ? Column(children: [_header(context), const Expanded(child: Center(child: CircularProgressIndicator()))])
          : Column(children: [
              _header(context),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    children: [
                      Row(children: [
                        _stat(context, Icons.groups_2_outlined, cs.primary, _students.length, 'Students'),
                        const SizedBox(width: 8),
                        _stat(context, Icons.male, Colors.blue.shade600, _students.where(_isMale).length, 'Male'),
                        const SizedBox(width: 8),
                        _stat(context, Icons.female, Colors.pink.shade400, _students.where(_isFemale).length, 'Female'),
                        const SizedBox(width: 8),
                        _stat(context, Icons.school_outlined, Colors.amber.shade800, _students.where(_isScholar).length, 'Scholarship'),
                      ]),
                      const SizedBox(height: 14),
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _search,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: 'Search name, phone, address ...',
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
                        const SizedBox(width: 10),
                        PopupMenuButton<String>(
                          tooltip: 'Filter',
                          onSelected: (v) => setState(() => _filter = v),
                          itemBuilder: (_) => [
                            for (final e in const {'all': 'All students', 'male': 'Male only', 'female': 'Female only', 'scholarship': 'Scholarship only'}.entries)
                              CheckedPopupMenuItem(value: e.key, checked: _filter == e.key, child: Text(e.value)),
                          ],
                          child: Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: _filter == 'all' ? cs.surface : cs.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                            ),
                            child: Icon(Icons.filter_alt_outlined, color: cs.primary),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          child: _selector(
                            context,
                            Icons.calendar_month_outlined,
                            PickField<int>(
                              isExpanded: true,
                              value: _sessionId,
                              decoration: const InputDecoration(labelText: 'Session', border: _plain, enabledBorder: _plain, focusedBorder: _plain, filled: false),
                              items: _sessions.map((s) => DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))).toList(),
                              onChanged: (v) {
                                _sessionId = v;
                                _load();
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _selector(
                            context,
                            Icons.layers_outlined,
                            PickField<int>(
                              isExpanded: true,
                              value: _query.isEmpty ? _classId : null,
                              decoration: InputDecoration(labelText: 'Class', enabled: _query.isEmpty, border: _plain, enabledBorder: _plain, focusedBorder: _plain, disabledBorder: _plain, filled: false),
                              items: _classes.map((c) => DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))).toList(),
                              onChanged: _query.isEmpty
                                  ? (v) {
                                      _classId = v;
                                      _load();
                                    }
                                  : null,
                            ),
                          ),
                        ),
                      ]),
                      if (viewingOld)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                          child: Text('You are looking at an earlier session. New students are always added to the current one.',
                              style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        ),
                      if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: ErrorBox(_error!)),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          child: Text('${visible.length} student(s)${_limited ? ' (showing the first 400)' : ''}', style: t.bodyMedium),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Sort',
                          onSelected: (v) => setState(() => _sort = v),
                          itemBuilder: (_) => [for (final e in sortLabels.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.swap_vert, size: 18, color: cs.primary),
                              const SizedBox(width: 6),
                              Text(sortLabels[_sort]!, style: const TextStyle(fontWeight: FontWeight.w600)),
                              const Icon(Icons.keyboard_arrow_down, size: 18),
                            ]),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      if (_loading)
                        const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                      else if (visible.isEmpty)
                        const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No students found.')))
                      else
                        for (final s in visible) _studentRow(context, s),
                    ],
                  ),
                ),
              ),
              if (_selecting)
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                  color: cs.surface,
                  child: SafeArea(
                    top: false,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        IconButton(tooltip: 'Cancel', onPressed: () => setState(_sel.clear), icon: const Icon(Icons.close)),
                        Expanded(child: Text('${_sel.length} selected', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                        TextButton(
                          onPressed: () => setState(() {
                            if (_sel.length == visible.length) {
                              _sel.clear();
                            } else {
                              _sel.addAll(visible.map(_idOf));
                            }
                          }),
                          child: Text(_sel.length == visible.length ? 'Clear' : 'Select all'),
                        ),
                      ]),
                      Row(children: [
                        Expanded(child: OutlinedButton.icon(onPressed: _exportSelected, icon: const Icon(Icons.download_outlined), label: const Text('Export'))),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
                            onPressed: _trashSelected,
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Move to trash'),
                          ),
                        ),
                      ]),
                    ]),
                  ),
                )
              else
              Container(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                color: cs.surface,
                child: SafeArea(
                  top: false,
                  child: Row(children: [
                    _actionTile(context, Icons.person_add_alt_1, 'Add', 'Student', _add),
                    const SizedBox(width: 8),
                    _actionTile(context, Icons.cloud_upload_outlined, 'Bulk', 'Upload', _bulk),
                    const SizedBox(width: 8),
                    _actionTile(context, Icons.call_split, 'Split', 'Class', canSplit ? _split : null),
                    const SizedBox(width: 8),
                    _actionTile(context, Icons.swap_horiz, 'Move', 'Students', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PromoteStudentsScreen())).then((_) {
                          if (mounted) _load();
                        })),
                  ]),
                ),
              ),
            ]),
      ),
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
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ColorTile(Icons.person_add_alt_1, color: cs.primary, size: 52),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Add Students', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                Text('Add multiple students at once', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          if (_error != null) ErrorBox(_error!),
          PickField<int>(
            value: _classId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Class *', prefixIcon: Icon(Icons.layers_outlined)),
            items: widget.classes.map((c) => DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))).toList(),
            onChanged: (v) => _classId = v,
          ),
          const SizedBox(height: 12),
          PickField<String>(
            value: _intake,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Intake', prefixIcon: Icon(Icons.history)),
            items: const [
              DropdownMenuItem(value: 'existing', child: Text('Existing / returning (no levies)', overflow: TextOverflow.ellipsis)),
              DropdownMenuItem(value: 'new', child: Text('New admission (charge levies)', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => _intake = v ?? 'existing',
          ),
          const SizedBox(height: 12),
          PickField<String>(
            value: _type,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Default student type', prefixIcon: Icon(Icons.school_outlined)),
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
              hintText: 'Enter or paste students here...',
              alignLabelWithHint: true,
              prefixIcon: Padding(padding: EdgeInsets.only(bottom: 70), child: Icon(Icons.description_outlined)),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(child: Text('Name, address, phone, date of birth (2015-03-28), type. Only the name is required.', style: tt.bodyMedium?.copyWith(height: 1.35))),
            ]),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.person_add_alt_1),
            label: const Text('Add Students'),
          ),
        ]),
      ),
    );
  }
}
