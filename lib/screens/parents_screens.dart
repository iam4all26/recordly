import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'admit_student_screen.dart';
import 'parents_detect_screen.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Future<bool> _confirm(BuildContext context, String title, String body, String yes) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
      ],
    ),
  );
  return ok == true;
}

Widget _busyChild(bool busy, String label) =>
    busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(label);

// ------------------------------------------------------------------ Parents

class ParentsScreen extends ConsumerStatefulWidget {
  const ParentsScreen({super.key});

  @override
  ConsumerState<ParentsScreen> createState() => _ParentsScreenState();
}

class _ParentsScreenState extends ConsumerState<ParentsScreen> {
  List<Map<String, dynamic>> _parents = [], _classes = [];
  int _total = 0;
  bool _loading = true;
  String? _error;
  final _search = TextEditingController();

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parents', query: {'q': _search.text.trim()}) as Map);
      _parents = _maps(d['parents']);
      _classes = _maps(d['classes']);
      _total = _i(d['total']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _post(String path, Map<String, dynamic> body) async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      if (mounted) _say(context, '${d['message'] ?? 'Done.'}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
  }

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final done = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ParentForm(parent: p),
    );
    if (done == true) _load();
  }

  Future<void> _link(Map<String, dynamic> p) async {
    final done = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LinkSheet(parentId: _i(p['id']), classes: _classes),
    );
    if (done == true) _load();
  }

  Future<void> _bulk() async {
    final done = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _BulkSheet(),
    );
    if (done == true) _load();
  }

  String _initials(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  String _filter = 'all'; // all | linked | unlinked

  List<Map<String, dynamic>> get _visible {
    if (_filter == 'linked') return _parents.where((p) => _maps(p['students']).isNotEmpty).toList();
    if (_filter == 'unlinked') return _parents.where((p) => _maps(p['students']).isEmpty).toList();
    return _parents;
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
                Text('Parents', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Manage parent accounts', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Material(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ParentsDetectScreen()));
                  if (mounted) _load(quiet: true);
                },
                child: const Tooltip(message: 'Detect parents', child: SizedBox(width: 46, height: 46, child: Icon(Icons.manage_search, color: Colors.white))),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _bulk,
                child: const Tooltip(message: 'Add many', child: SizedBox(width: 46, height: 46, child: Icon(Icons.groups_2_outlined, color: Colors.white))),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _stat(BuildContext context, IconData icon, Color color, int n, String label, String key) {
    final on = _filter == key;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _filter = key),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: on ? 0.22 : 0.12),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? color : Colors.transparent, width: 1.5),
          ),
          child: Column(children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 4),
            Text('$n', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> p) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final kids = _maps(p['students']);
    final name = '${p['name']}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 6),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: cs.primary.withValues(alpha: 0.12),
            child: Text(_initials(name), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              const SizedBox(height: 3),
              Row(children: [
                Icon(Icons.phone_outlined, size: 15, color: cs.onSurfaceVariant),
                const SizedBox(width: 5),
                Expanded(child: Text('${p['phone']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall)),
              ]),
              if ('${p['email'] ?? ''}'.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(children: [
                    Icon(Icons.mail_outline, size: 15, color: cs.onSurfaceVariant),
                    const SizedBox(width: 5),
                    Expanded(child: Text('${p['email']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall)),
                  ]),
                ),
            ]),
          ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (v) async {
            if (v == 'edit' || v == 'reset') _edit(p);
            if (v == 'link') _link(p);
            if (v == 'delete' && await _confirm(context, 'Delete parent?', 'Delete ${p['name']}, their student links and messages? This cannot be undone.', 'Delete')) {
              _post('parents/delete', {'id': _i(p['id'])});
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.edit_outlined), title: Text('Edit parent'))),
            const PopupMenuItem(value: 'reset', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.key_outlined), title: Text('Reset password'))),
            const PopupMenuItem(value: 'link', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.link), title: Text('Link students'))),
            PopupMenuItem(value: 'delete', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.delete_outline, color: Colors.red.shade600), title: Text('Delete', style: TextStyle(color: Colors.red.shade600)))),
          ],
        ),
        ]),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (kids.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.link_off, size: 15, color: Colors.orange.shade800),
                  const SizedBox(width: 6),
                  Text('No students linked yet', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.orange.shade800)),
                ]),
              )
            else
              for (final s in kids)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: cs.primary.withValues(alpha: 0.18)),
                  ),
                  child: Row(children: [
                    Icon(Icons.school_outlined, size: 16, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${s['name']} (${s['class'] ?? '-'})${s['relationship'] != null && '${s['relationship']}'.isNotEmpty ? ' - ${s['relationship']}' : ''}${s['is_primary'] == true ? '  *' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () async {
                        if (await _confirm(context, 'Remove link?', 'Unlink ${s['name']} from ${p['name']}?', 'Remove')) {
                          _post('parents/unlink', {'parent_id': _i(p['id']), 'student_id': _i(s['student_id'])});
                        }
                      },
                      child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.close, size: 16, color: cs.onSurfaceVariant)),
                    ),
                  ]),
                ),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final visible = _visible;
    final linked = _parents.where((p) => _maps(p['students']).isNotEmpty).length;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.person_add_alt_1), label: const Text('Add parent')),
      body: Column(children: [
        _header(context),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(14, 4, 14, 96), children: [
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _load(),
                    decoration: InputDecoration(
                      hintText: 'Search name, email or phone...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _load),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                PopupMenuButton<String>(
                  tooltip: 'Filter',
                  onSelected: (v) => setState(() => _filter = v),
                  itemBuilder: (_) => [
                    CheckedPopupMenuItem(value: 'all', checked: _filter == 'all', child: const Text('All parents')),
                    CheckedPopupMenuItem(value: 'linked', checked: _filter == 'linked', child: const Text('Linked')),
                    CheckedPopupMenuItem(value: 'unlinked', checked: _filter == 'unlinked', child: const Text('Not linked')),
                  ],
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                    ),
                    child: Icon(Icons.filter_alt_outlined, color: cs.primary),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                _stat(context, Icons.groups_2_outlined, cs.primary, _total, 'Parents', 'all'),
                const SizedBox(width: 10),
                _stat(context, Icons.link, Colors.green.shade600, linked, 'Linked', 'linked'),
                const SizedBox(width: 10),
                _stat(context, Icons.link_off, Colors.orange.shade700, _parents.length - linked, 'Not Linked', 'unlinked'),
              ]),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && visible.isEmpty && _error == null) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No parents found.', style: t.bodyMedium))),
              for (final p in visible) _card(context, p),
            ]),
          ),
        ),
      ]),
    );
  }
}

Widget _sheetHead(BuildContext context, IconData icon, String title, String subtitle) {
  final cs = Theme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(children: [
      ColorTile(icon, color: cs.primary, size: 46),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    ]),
  );
}

class _ParentForm extends ConsumerStatefulWidget {
  final Map<String, dynamic>? parent;
  const _ParentForm({this.parent});

  @override
  ConsumerState<_ParentForm> createState() => _ParentFormState();
}

class _ParentFormState extends ConsumerState<_ParentForm> {
  late final _name = TextEditingController(text: '${widget.parent?['name'] ?? ''}');
  late final _phone = TextEditingController(text: '${widget.parent?['phone'] ?? ''}');
  late final _email = TextEditingController(text: '${widget.parent?['email'] ?? ''}');
  late final _address = TextEditingController(text: '${widget.parent?['address'] ?? ''}');
  final _pass = TextEditingController();
  bool _busy = false, _showPass = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'parents/save', body: {
        if (widget.parent != null) 'id': _i(widget.parent!['id']),
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'email': _email.text.trim(),
        'address': _address.text.trim(),
        'password': _pass.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.parent != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _sheetHead(context, edit ? Icons.key_outlined : Icons.person_add_alt_1, edit ? 'Edit Parent' : 'Add Parent',
              edit ? 'Update parent details or reset their password' : 'Create a new parent account'),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name *', prefixIcon: Icon(Icons.person_outline))),
          const SizedBox(height: 10),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone number *', prefixIcon: Icon(Icons.phone_outlined))),
          const SizedBox(height: 10),
          TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (optional)', prefixIcon: Icon(Icons.mail_outline))),
          const SizedBox(height: 10),
          TextField(controller: _address, decoration: const InputDecoration(labelText: 'Address (optional)', prefixIcon: Icon(Icons.location_on_outlined))),
          const SizedBox(height: 10),
          TextField(
            controller: _pass,
            keyboardType: TextInputType.number,
            maxLength: 6,
            obscureText: !_showPass,
            decoration: InputDecoration(
              labelText: edit ? 'New password (6 digits)' : 'Password (6 digits) *',
              helperText: edit ? 'Leave empty to keep the current password' : null,
              counterText: '',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(icon: Icon(_showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => _showPass = !_showPass)),
            ),
          ),
          const SizedBox(height: 8),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8)],
          FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: _busy ? const SizedBox.shrink() : Icon(edit ? Icons.check : Icons.person_add_alt_1),
            label: _busyChild(_busy, edit ? 'Update Parent' : 'Save'),
          ),
        ]),
      ),
    );
  }
}

class _LinkSheet extends ConsumerStatefulWidget {
  final int parentId;
  final List<Map<String, dynamic>> classes;
  const _LinkSheet({required this.parentId, required this.classes});

  @override
  ConsumerState<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends ConsumerState<_LinkSheet> {
  List<Map<String, dynamic>> _students = [];
  final Set<int> _picked = {};
  int? _classId;
  String _relation = 'Parent';
  bool _primary = false, _busy = false, _loadingStudents = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  Future<void> _loadStudents(int classId) async {
    setState(() {
      _loadingStudents = true;
      _students = [];
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'prefects/students', query: {'class_id': classId}) as Map);
      _students = _maps(d['students']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load students.';
    }
    if (mounted) setState(() => _loadingStudents = false);
  }

  Future<void> _save() async {
    if (_picked.isEmpty) {
      setState(() => _error = 'Tick at least one student.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _ctrl.authed('POST', 'parents/link', body: {
        'parent_id': widget.parentId,
        'student_ids': _picked.toList(),
        'relationship': _relation,
        'is_primary': _primary,
      });
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _sheetHead(context, Icons.link, 'Link Students', 'Attach existing students to this parent'),
          PickCard<int>(
            label: 'Class',
            icon: Icons.layers_outlined,
            value: _classId,
            items: [for (final c in widget.classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
            onChanged: (v) {
              setState(() => _classId = v);
              if (v != null) _loadStudents(v);
            },
          ),
          if (_loadingStudents) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
          if (!_loadingStudents && _classId != null && _students.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No students in this class.')),
          const SizedBox(height: 6),
          for (final s in _students)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _picked.contains(_i(s['id'])) ? _picked.remove(_i(s['id'])) : _picked.add(_i(s['id']))),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Checkbox(
                    value: _picked.contains(_i(s['id'])),
                    onChanged: (v) => setState(() => v == true ? _picked.add(_i(s['id'])) : _picked.remove(_i(s['id']))),
                  ),
                  PersonAvatar(name: '${s['name']}', radius: 20, studentId: int.tryParse('${s['id']}')),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                      if ('${s['reg_number'] ?? ''}'.isNotEmpty) Text('${s['reg_number']}', style: Theme.of(context).textTheme.bodySmall),
                    ]),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          PickCard<String>(
            label: 'Relationship',
            icon: Icons.family_restroom,
            value: _relation,
            items: const [
              DropdownMenuItem(value: 'Parent', child: Text('Parent')),
              DropdownMenuItem(value: 'Father', child: Text('Father')),
              DropdownMenuItem(value: 'Mother', child: Text('Mother')),
              DropdownMenuItem(value: 'Guardian', child: Text('Guardian')),
            ],
            onChanged: (v) => setState(() => _relation = v ?? _relation),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 2, 6, 2),
            decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
            child: Row(children: [
              ColorTile(Icons.star_outline, color: cs.primary, size: 34),
              const SizedBox(width: 10),
              const Expanded(child: Text('Primary contact for these students', style: TextStyle(fontWeight: FontWeight.w700))),
              Switch(value: _primary, onChanged: (v) => setState(() => _primary = v)),
            ]),
          ),
          const SizedBox(height: 10),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8)],
          FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: _busy ? const SizedBox.shrink() : const Icon(Icons.link),
            label: _busyChild(_busy, 'Link ${_picked.length} Student(s)'),
          ),
        ]),
      ),
    );
  }
}

class _BulkSheet extends ConsumerStatefulWidget {
  const _BulkSheet();

  @override
  ConsumerState<_BulkSheet> createState() => _BulkSheetState();
}

class _BulkSheetState extends ConsumerState<_BulkSheet> {
  final _data = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'parents/bulk', body: {'data': _data.text}) as Map);
      _result = d;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final skipped = ((_result?['skipped']) as List?)?.map((e) => '$e').toList() ?? const <String>[];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _sheetHead(context, Icons.layers_outlined, 'Add Many Parents', 'Create multiple parent accounts at once'),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info, color: cs.primary, size: 20),
              const SizedBox(width: 10),
              const Expanded(child: Text('One parent per line: Name, Phone. The default password is 123456 and an email is generated for each.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
            ]),
          ),
          const SizedBox(height: 12),
          TextField(controller: _data, minLines: 6, maxLines: 10, decoration: const InputDecoration(hintText: 'Musa Ibrahim, 08012345678\nAisha Bello, 08098765432')),
          if (_error != null) ...[const SizedBox(height: 8), ErrorBox(_error!)],
          if (_result != null) ...[
            const SizedBox(height: 8),
            Text('${_result!['message']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final s in skipped) Text('Skipped: $s', style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: 12),
          if (_result == null)
            FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: _busy ? const SizedBox.shrink() : const Icon(Icons.person_add_alt_1),
              label: _busyChild(_busy, 'Create Parents'),
            )
          else
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Done')),
        ]),
      ),
    );
  }
}


// ------------------------------------------------------------------ Student logins

String _loginInitials(String n) {
  final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
  return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
}

class StudentLoginsScreen extends ConsumerStatefulWidget {
  const StudentLoginsScreen({super.key});

  @override
  ConsumerState<StudentLoginsScreen> createState() => _StudentLoginsScreenState();
}

class _StudentLoginsScreenState extends ConsumerState<StudentLoginsScreen> {
  List<Map<String, dynamic>> _sessions = [], _classes = [], _students = [];
  int? _sid, _cid, _currentSid;
  bool _loading = true;
  String? _error;
  String _filter = 'all'; // all | active | inactive
  final _search = TextEditingController();

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _off(Map<String, dynamic> s) => s['inactive'] == true;

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'student-logins', query: {
        if (_sid != null) 'session_id': _sid,
        if (_cid != null) 'class_id': _cid,
        'q': _search.text.trim(),
        'all': 1,
      }) as Map);
      _sessions = _maps(d['sessions']);
      _classes = _maps(d['classes']);
      _students = _maps(d['students']);
      _sid = _i(d['session_id']);
      _currentSid = _i(d['current_session_id']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _edit(Map<String, dynamic> s) async {
    final done = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LoginForm(student: s, classes: _classes),
    );
    if (done == true) _load();
  }

  Future<void> _toggle(Map<String, dynamic> s) async {
    final off = _off(s);
    final ok = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _StatusSheet(student: s, toActive: off),
    );
    if (ok != true) return;
    try {
      if (off) {
        await _ctrl.authed('POST', 'students/status', body: {'id': _i(s['id']), 'status': 'active'});
      } else {
        await _ctrl.authed('POST', 'student-logins/deactivate', body: {'id': _i(s['id'])});
      }
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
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
                Text('Student Logins', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Manage student accounts', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.groups_2_outlined, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _stat(IconData icon, Color color, int n, String label, String key) {
    final on = _filter == key;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _filter = key),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: on ? 0.22 : 0.12),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? color : Colors.transparent, width: 1.5),
          ),
          child: Column(children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text('$n', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Map<String, dynamic> s) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final off = _off(s);
    final tone = off ? Colors.red.shade600 : Colors.green.shade700;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _edit(s),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 2, 10),
          child: Row(children: [
            PersonAvatar(name: '${s['name']}', radius: 21, studentId: int.tryParse('${s['id']}')),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text('${s['reg_number'] ?? ''}  ·  ${s['class'] ?? 'No class'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
              ]),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
              child: Text(off ? 'Inactive' : 'Active', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: tone)),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              onSelected: (v) => v == 'edit' ? _edit(s) : _toggle(s),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.edit_outlined), title: Text('Edit login'))),
                PopupMenuItem(
                  value: 'off',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(off ? Icons.history : Icons.block, color: off ? null : Colors.red.shade600),
                    title: Text(off ? 'Move back to active' : 'Mark inactive', style: TextStyle(color: off ? null : Colors.red.shade600)),
                  ),
                ),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final inactive = _students.where(_off).length;
    final active = _students.length - inactive;
    final visible = _filter == 'active' ? _students.where((s) => !_off(s)).toList() : _filter == 'inactive' ? _students.where(_off).toList() : _students;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdmitStudentScreen()));
          if (mounted) _load(quiet: true);
        },
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Login'),
      ),
      body: Column(children: [
        _header(context),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(14, 4, 14, 96), children: [
              PickCard<int>(
                label: 'Session',
                icon: Icons.calendar_month_outlined,
                value: _sid,
                items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}${_i(s['id']) == _currentSid ? ' (current)' : ''}'))],
                onChanged: (v) {
                  _sid = v;
                  _load();
                },
              ),
              const SizedBox(height: 10),
              PickCard<int>(
                label: 'Class',
                icon: Icons.layers_outlined,
                value: _cid ?? 0,
                items: [
                  const DropdownMenuItem(value: 0, child: Text('All classes')),
                  for (final c in _classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}')),
                ],
                onChanged: (v) {
                  _cid = (v == null || v == 0) ? null : v;
                  _load();
                },
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _load(),
                    decoration: InputDecoration(
                      hintText: 'Search name or reg number...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _load),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                PopupMenuButton<String>(
                  tooltip: 'Filter',
                  onSelected: (v) => setState(() => _filter = v),
                  itemBuilder: (_) => [
                    CheckedPopupMenuItem(value: 'all', checked: _filter == 'all', child: const Text('All students')),
                    CheckedPopupMenuItem(value: 'active', checked: _filter == 'active', child: const Text('Active')),
                    CheckedPopupMenuItem(value: 'inactive', checked: _filter == 'inactive', child: const Text('Inactive')),
                  ],
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                    child: Icon(Icons.filter_alt_outlined, color: cs.primary),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                _stat(Icons.groups_2_outlined, cs.primary, _students.length, 'Students', 'all'),
                const SizedBox(width: 10),
                _stat(Icons.check_circle_outline, Colors.green.shade600, active, 'Active', 'active'),
                const SizedBox(width: 10),
                _stat(Icons.block, Colors.red.shade600, inactive, 'Inactive', 'inactive'),
              ]),
              const SizedBox(height: 12),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && visible.isEmpty && _error == null) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('No students found.', style: t.bodyMedium))),
              for (final s in visible) _row(context, s),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Confirmation sheet for marking a student inactive, or moving them back to active.
class _StatusSheet extends StatelessWidget {
  final Map<String, dynamic> student;
  final bool toActive;
  const _StatusSheet({required this.student, required this.toActive});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sheetHead(context, toActive ? Icons.history : Icons.block, toActive ? 'Move Back to Active' : 'Mark Student Inactive',
            toActive ? 'Reactivate this student\'s login?' : 'Disable the student\'s login without deleting their record.'),
        if (toActive)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
            child: Row(children: [
              PersonAvatar(name: '${student['name']}', radius: 22, studentId: int.tryParse('${student['id']}')),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${student['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text('${student['reg_number'] ?? ''}  ·  ${student['class'] ?? 'No class'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Text('Inactive', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.red.shade600)),
              ),
            ]),
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900),
              const SizedBox(width: 10),
              Expanded(child: Text('${student['name']} will not be able to log in until you reactivate the account.', style: const TextStyle(fontWeight: FontWeight.w600))),
            ]),
          ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel'))),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: Icon(toActive ? Icons.check : Icons.block, size: 20),
              label: Text(toActive ? 'Reactivate' : 'Mark Inactive', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _LoginForm extends ConsumerStatefulWidget {
  final Map<String, dynamic> student;
  final List<Map<String, dynamic>> classes;
  const _LoginForm({required this.student, required this.classes});

  @override
  ConsumerState<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends ConsumerState<_LoginForm> {
  late final _name = TextEditingController(text: '${widget.student['name']}');
  final _pass = TextEditingController();
  late int? _classId = widget.student['class_id'] == null ? null : _i(widget.student['class_id']);
  bool _busy = false, _showPass = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_classId == null) {
      setState(() => _error = 'Choose a class.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'student-logins/save', body: {
        'id': _i(widget.student['id']),
        'name': _name.text.trim(),
        'class_id': _classId,
        'password': _pass.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _sheetHead(context, Icons.key_outlined, 'Edit Student Login', 'Update student details or reset password'),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline))),
          const SizedBox(height: 10),
          PickCard<int>(
            label: 'Class (current session)',
            icon: Icons.layers_outlined,
            value: _classId,
            items: [for (final c in widget.classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
            onChanged: (v) => setState(() => _classId = v),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _pass,
            keyboardType: TextInputType.number,
            maxLength: 6,
            obscureText: !_showPass,
            decoration: InputDecoration(
              labelText: 'New password (6 digits)',
              helperText: 'Leave empty to keep the current password',
              counterText: '',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(icon: Icon(_showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => _showPass = !_showPass)),
            ),
          ),
          const SizedBox(height: 8),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8)],
          FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: _busy ? const SizedBox.shrink() : const Icon(Icons.check),
            label: _busyChild(_busy, 'Save Changes'),
          ),
        ]),
      ),
    );
  }
}
