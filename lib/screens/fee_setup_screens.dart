import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

Future<bool> _confirm(BuildContext context, String title, String body) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes, continue')),
      ],
    ),
  );
  return r == true;
}

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

/// Shared loading of sessions, terms and classes (fees/options).
mixin _Scope<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  List<Map<String, dynamic>> sessions = [], terms = [], classes = [];
  int? sessionId, termId;
  String? scopeError;

  AppController get ctrl => ref.read(appProvider.notifier);

  List<Map<String, dynamic>> get termsOfSession => terms.where((t) => _i(t['session_id']) == sessionId).toList();

  Future<bool> loadScope() async {
    try {
      final o = Map<String, dynamic>.from(await ctrl.cachedGet('fees/options') as Map);
      sessions = _maps(o['sessions']);
      terms = _maps(o['terms']);
      classes = _maps(o['classes']);
      sessionId = (o['current_session_id'] as num?)?.toInt() ?? (sessions.isNotEmpty ? _i(sessions.first['id']) : null);
      termId = (o['current_term_id'] as num?)?.toInt();
      if (termId == null || !termsOfSession.any((t) => _i(t['id']) == termId)) {
        final ts = termsOfSession;
        termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
      }
      return true;
    } on ApiException catch (e) {
      scopeError = e.message;
    } catch (_) {
      scopeError = 'Could not load. Check your connection.';
    }
    return false;
  }

  Widget sessionField({required VoidCallback onChange}) => PickField<int?>(
        value: sessionId,
        decoration: const InputDecoration(labelText: 'Session'),
        items: sessions.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
        onChanged: (v) {
          sessionId = v;
          final ts = termsOfSession;
          termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
          onChange();
        },
      );

  Widget termField({required VoidCallback onChange}) => PickField<int?>(
        value: termId,
        decoration: const InputDecoration(labelText: 'Term'),
        items: termsOfSession.map((t) => DropdownMenuItem<int?>(value: _i(t['id']), child: Text('${t['name']}'))).toList(),
        onChanged: (v) {
          termId = v;
          onChange();
        },
      );
}

// ───────────────────────── Set up fees ─────────────────────────

class SetUpFeesScreen extends ConsumerStatefulWidget {
  /// Opens on the Levies tab (used by the "Set up levies" card).
  final bool levies;
  const SetUpFeesScreen({super.key, this.levies = false});

  @override
  ConsumerState<SetUpFeesScreen> createState() => _SetUpFeesScreenState();
}

class _SetUpFeesScreenState extends ConsumerState<SetUpFeesScreen> {
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    final roles = ref.read(appProvider).profile?.roles ?? const <String>[];
    _isAdmin = roles.contains('admin') || roles.contains('super_admin');
  }

  @override
  Widget build(BuildContext context) {
    // The bursar can set levies but not the school fee itself.
    return DefaultTabController(
      length: _isAdmin ? 2 : 1,
      initialIndex: (widget.levies && _isAdmin) ? 1 : 0,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.levies ? 'Set up levies' : 'Set up fees'),
          bottom: TabBar(tabs: [
            if (_isAdmin) const Tab(text: 'School fee'),
            const Tab(text: 'Levies'),
          ]),
        ),
        body: TabBarView(children: [
          if (_isAdmin) const _SchoolFeeTab(),
          const _LeviesTab(),
        ]),
      ),
    );
  }
}

class _SchoolFeeTab extends ConsumerStatefulWidget {
  const _SchoolFeeTab();

  @override
  ConsumerState<_SchoolFeeTab> createState() => _SchoolFeeTabState();
}

class _SchoolFeeTabState extends ConsumerState<_SchoolFeeTab> with _Scope<_SchoolFeeTab>, AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>> _fees = [], _sections = [];
  final Set<int> _pickSections = {}, _pickDelete = {};
  final _amount = TextEditingController();
  bool _allTerms = false, _loading = true, _busy = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final ok = await loadScope();
    if (!ok) {
      if (mounted) setState(() { _error = scopeError; _loading = false; });
      return;
    }
    await _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() { if (!quiet) _loading = true; _error = null; });
    try {
      final d = Map<String, dynamic>.from(await ctrl.authed('GET', 'feesetup/fees',
          query: {if (sessionId != null) 'session_id': sessionId, if (termId != null) 'term_id': termId}) as Map);
      _fees = _maps(d['fees']);
      _sections = _maps(d['sections']);
      _pickDelete.clear();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final amt = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (sessionId == null || (!_allTerms && termId == null)) return _say(context, 'Choose a session and term.');
    if (_pickSections.isEmpty) return _say(context, 'Select at least one section.');
    if (amt == null || amt <= 0) return _say(context, 'Enter a valid fee amount.');
    final ok = await _confirm(context, 'Set school fee',
        'Set ${naira(amt)} for ${_pickSections.length} section(s) for ${_allTerms ? 'ALL terms in the session' : 'the chosen term'}? Existing fees will be replaced.');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await ctrl.authed('POST', 'feesetup/fees/save', body: {
        'session_id': sessionId,
        if (!_allTerms) 'term_id': termId,
        'all_terms': _allTerms,
        'section_ids': _pickSections.toList(),
        'amount': amt,
      }) as Map);
      if (mounted) _say(context, '${r['message'] ?? 'Saved.'}');
      _amount.clear();
      _pickSections.clear();
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete() async {
    if (_pickDelete.isEmpty) return;
    final ok = await _confirm(context, 'Delete fee records',
        'Delete ${_pickDelete.length} fee record(s)? Students in those sections will have no school fee for that term.');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ctrl.authed('POST', 'feesetup/fees/delete', body: {'ids': _pickDelete.toList()});
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not delete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        if (sessions.isNotEmpty) ...[
          sessionField(onChange: () { setState(() {}); _load(); }),
          const SizedBox(height: 12),
          termField(onChange: () { setState(() {}); _load(); }),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Set a school fee', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 4, children: _sections.map((s) {
                  final id = _i(s['id']);
                  return FilterChip(
                    label: Text('${s['name']}'),
                    selected: _pickSections.contains(id),
                    onSelected: (v) => setState(() => v ? _pickSections.add(id) : _pickSections.remove(id)),
                  );
                }).toList()),
                const SizedBox(height: 10),
                TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Fee amount (₦)'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Apply to all terms in this session'),
                  value: _allTerms,
                  onChanged: (v) => setState(() => _allTerms = v),
                ),
                SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Save fee'))),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Text('Fees already set', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
            if (_pickDelete.isNotEmpty)
              TextButton.icon(onPressed: _busy ? null : _delete, icon: const Icon(Icons.delete_outline), label: Text('Delete (${_pickDelete.length})')),
          ]),
        ],
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _fees.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(16), child: Text('No school fees set for this term yet.')),
        for (final f in _fees)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: CheckboxListTile(
                value: _pickDelete.contains(_i(f['id'])),
                onChanged: (v) => setState(() => v == true ? _pickDelete.add(_i(f['id'])) : _pickDelete.remove(_i(f['id']))),
                title: Text('${f['section']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${f['term']}'),
                secondary: Text(naira(f['amount'] as num), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              ),
            ),
          ),
      ]),
    );
  }
}

class _LeviesTab extends ConsumerStatefulWidget {
  const _LeviesTab();

  @override
  ConsumerState<_LeviesTab> createState() => _LeviesTabState();
}

class _LeviesTabState extends ConsumerState<_LeviesTab> with _Scope<_LeviesTab>, AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>> _sections = [], _levies = [];
  final Map<int, TextEditingController> _ctl = {};
  final _newName = TextEditingController();
  int? _sectionId;
  num _tuition = 0;
  bool _allSections = false, _allTerms = false, _loading = true, _busy = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _newName.dispose();
    for (final c in _ctl.values) { c.dispose(); }
    super.dispose();
  }

  Future<void> _boot() async {
    final ok = await loadScope();
    if (!ok) {
      if (mounted) setState(() { _error = scopeError; _loading = false; });
      return;
    }
    await _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() { if (!quiet) _loading = true; _error = null; });
    try {
      final d = Map<String, dynamic>.from(await ctrl.authed('GET', 'feesetup/levies',
          query: {if (_sectionId != null) 'section_id': _sectionId, if (termId != null) 'term_id': termId}) as Map);
      _levies = _maps(d['levies']);
      if (_sections.isEmpty) _sections = _maps(d['sections']);
      if (_sectionId == null && d['section_id'] != null) _sectionId = _i(d['section_id']);
      _tuition = (d['tuition'] as num?) ?? 0;
      for (final l in _levies) {
        final id = _i(l['id']);
        final v = (l['amount'] as num?) ?? 0;
        final c = _ctl.putIfAbsent(id, () => TextEditingController());
        c.text = v == 0 ? '' : '$v';
      }
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  num get _levyTotal => _levies.fold<num>(0, (a, l) => a + (double.tryParse(_ctl[_i(l['id'])]?.text.trim() ?? '') ?? 0));

  Future<void> _add() async {
    final n = _newName.text.trim();
    if (n.isEmpty) return _say(context, 'Enter the levy name.');
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await ctrl.authed('POST', 'feesetup/levies/add', body: {'name': n}) as Map);
      _newName.clear();
      if (mounted) _say(context, '${r['message'] ?? 'Added.'}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not add. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove(Map<String, dynamic> l) async {
    final ok = await _confirm(context, 'Delete levy', 'Delete "${l['name']}" and every price set for it in all sections and terms?');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ctrl.authed('POST', 'feesetup/levies/delete', body: {'id': _i(l['id'])});
      _ctl.remove(_i(l['id']))?.dispose();
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not delete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    final amounts = <String, double>{};
    for (final l in _levies) {
      final txt = _ctl[_i(l['id'])]?.text.trim().replaceAll(',', '') ?? '';
      final v = txt.isEmpty ? 0.0 : double.tryParse(txt);
      if (v == null || v < 0) return _say(context, 'Check the amount for ${l['name']}.');
      amounts['${l['id']}'] = v;
    }
    if (amounts.isEmpty) return _say(context, 'There are no levies yet.');
    if (_allSections || _allTerms) {
      final ok = await _confirm(context, 'Apply widely',
          'These prices will be applied to ${_allSections ? 'ALL sections' : 'this section'} and ${_allTerms ? 'ALL terms in the session' : 'this term'}, replacing existing prices.');
      if (!ok) return;
    }
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await ctrl.authed('POST', 'feesetup/levies/save', body: {
        'section_id': _sectionId,
        'term_id': termId,
        'session_id': sessionId,
        'amounts': amounts,
        'all_sections': _allSections,
        'all_terms': _allTerms,
      }) as Map);
      if (mounted) _say(context, '${r['message'] ?? 'Saved.'}');
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        if (sessions.isNotEmpty) ...[
          sessionField(onChange: () { setState(() {}); _load(); }),
          const SizedBox(height: 12),
          termField(onChange: () { setState(() {}); _load(); }),
          const SizedBox(height: 12),
          PickField<int?>(
            value: _sectionId,
            decoration: const InputDecoration(labelText: 'Section'),
            items: _sections.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
            onChanged: (v) { setState(() => _sectionId = v); _load(); },
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Expanded(child: Text('School fee (set in the other tab)', style: t.bodyMedium)),
                Text(naira(_tuition), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(
                  child: TextField(
                    controller: _newName,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'New levy name', hintText: 'For example, Sports', isDense: true),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add), label: const Text('Add')),
              ]),
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _levies.isEmpty && _error == null && sessions.isNotEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Text('No levies yet. Add one above.')),
        for (final l in _levies)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
                child: Row(children: [
                  Expanded(child: Text('${l['name']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                  SizedBox(
                    width: 132,
                    child: TextField(
                      controller: _ctl[_i(l['id'])],
                      onChanged: (_) => setState(() {}),
                      textAlign: TextAlign.right,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(prefixText: '₦ ', hintText: '0', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                    ),
                  ),
                  IconButton(onPressed: _busy ? null : () => _remove(l), icon: const Icon(Icons.delete_outline)),
                ]),
              ),
            ),
          ),
        if (_levies.isNotEmpty) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Expanded(child: Text('Fresh student total', style: t.bodyMedium)),
                Text(naira(_tuition + _levyTotal), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Apply to all sections'), subtitle: const Text('Use these prices for every section'), value: _allSections, onChanged: (v) => setState(() => _allSections = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Apply to all terms'), subtitle: const Text('Every term in this session'), value: _allTerms, onChanged: (v) => setState(() => _allTerms = v)),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Save levy prices'))),
          const SizedBox(height: 24),
        ],
      ]),
    );
  }
}

// ───────────────────────── Assign fees ─────────────────────────

class AssignFeesScreen extends ConsumerStatefulWidget {
  const AssignFeesScreen({super.key});

  @override
  ConsumerState<AssignFeesScreen> createState() => _AssignFeesScreenState();
}

class _AssignFeesScreenState extends ConsumerState<AssignFeesScreen> with _Scope<AssignFeesScreen> {
  int? _classId;
  List<Map<String, dynamic>> _students = [], _batches = [];
  final Set<int> _picked = {};
  final _title = TextEditingController(), _amount = TextEditingController();
  bool _wholeClass = true, _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final ok = await loadScope();
    if (!ok) {
      if (mounted) setState(() { _error = scopeError; _loading = false; });
      return;
    }
    if (classes.isNotEmpty) _classId = _i(classes.first['id']);
    await _load();
  }

  Future<void> _load() async {
    if (sessionId == null || termId == null || _classId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final d = Map<String, dynamic>.from(await ctrl.authed('GET', 'extra/list',
          query: {'session_id': sessionId, 'term_id': termId, 'class_id': _classId}) as Map);
      _students = _maps(d['students']);
      _batches = _maps(d['batches']);
      _picked.clear();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Map<String, dynamic> get _scope => {'session_id': sessionId, 'term_id': termId, 'class_id': _classId};

  Future<void> _assign() async {
    final title = _title.text.trim();
    final amt = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (title.isEmpty || amt == null || amt <= 0) return _say(context, 'Enter a fee name and a valid amount.');
    if (!_wholeClass && _picked.isEmpty) return _say(context, 'Select at least one student.');
    final who = _wholeClass ? 'all ${_students.length} students in the class' : '${_picked.length} selected student(s)';
    final ok = await _confirm(context, 'Assign fee', 'Add "$title" (${naira(amt)}) to $who? It will be added to what they owe this term.');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await ctrl.authed('POST', 'extra/assign', body: {
        ..._scope,
        'mode': _wholeClass ? 'class' : 'students',
        'title': title,
        'amount': amt,
        if (!_wholeClass) 'student_ids': _picked.toList(),
      }) as Map);
      if (mounted) _say(context, '${r['message'] ?? 'Assigned.'}');
      _title.clear();
      _amount.clear();
      await _load();
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not assign. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _deleteBatch(Map<String, dynamic> b) async {
    final ok = await _confirm(context, 'Delete fee batch',
        'Remove "${b['title']}" (${naira(b['amount'] as num)}) from ${b['count']} student(s) in this class?');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ctrl.authed('POST', 'extra/delete', body: {..._scope, 'title': b['title'], 'amount': b['amount']});
      await _load();
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not delete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _editBatch(Map<String, dynamic> b) async {
    final tc = TextEditingController(text: '${b['title']}');
    final ac = TextEditingController(text: '${b['amount']}');
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Edit fee batch'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: tc, decoration: const InputDecoration(labelText: 'Fee name')),
          const SizedBox(height: 10),
          TextField(controller: ac, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount (₦)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    );
    final nt = tc.text.trim();
    final na = double.tryParse(ac.text.trim().replaceAll(',', ''));
    tc.dispose();
    ac.dispose();
    if (go != true) return;
    if (nt.isEmpty || na == null || na <= 0) return _say(context, 'Enter a fee name and a valid amount.');
    setState(() => _busy = true);
    try {
      await ctrl.authed('POST', 'extra/edit', body: {
        ..._scope,
        'old_title': b['title'],
        'old_amount': b['amount'],
        'new_title': nt,
        'new_amount': na,
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not update. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Assign fees')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_error != null) ErrorBox(_error!),
          if (sessions.isNotEmpty) ...[
            sessionField(onChange: () { setState(() {}); _load(); }),
            const SizedBox(height: 12),
            termField(onChange: () { setState(() {}); _load(); }),
            const SizedBox(height: 12),
            PickField<int?>(
              value: _classId,
              decoration: const InputDecoration(labelText: 'Class'),
              items: classes.map((c) => DropdownMenuItem<int?>(value: _i(c['id']), child: Text('${c['name']}'))).toList(),
              onChanged: (v) { setState(() => _classId = v); _load(); },
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('New extra fee', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  TextField(controller: _title, decoration: const InputDecoration(labelText: 'Fee name (e.g. Excursion)')),
                  const SizedBox(height: 10),
                  TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount (₦)')),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Whole class')),
                      ButtonSegment(value: false, label: Text('Chosen students')),
                    ],
                    selected: {_wholeClass},
                    onSelectionChanged: (s) => setState(() => _wholeClass = s.first),
                  ),
                  if (!_wholeClass) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: Text('${_picked.length} of ${_students.length} selected', style: t.bodySmall)),
                      TextButton(
                        onPressed: () => setState(() {
                          if (_picked.length == _students.length) { _picked.clear(); } else { _picked..clear()..addAll(_students.map((s) => _i(s['id']))); }
                        }),
                        child: Text(_picked.length == _students.length ? 'Clear all' : 'Select all'),
                      ),
                    ]),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView(shrinkWrap: true, children: [
                        for (final s in _students)
                          CheckboxListTile(
                            dense: true,
                            value: _picked.contains(_i(s['id'])),
                            onChanged: (v) => setState(() => v == true ? _picked.add(_i(s['id'])) : _picked.remove(_i(s['id']))),
                            title: Text('${s['name']}'),
                            subtitle: (s['reg_number'] ?? '').toString().isEmpty ? null : Text('${s['reg_number']}'),
                          ),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _assign, child: const Text('Assign fee'))),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Text('Already assigned in this class', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
          ],
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _batches.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(16), child: Text('No extra fees assigned for this term yet.')),
          for (final b in _batches)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  title: Text('${b['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${naira(b['amount'] as num)} · ${b['count']} student(s)'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(onPressed: _busy ? null : () => _editBatch(b), icon: const Icon(Icons.edit_outlined)),
                    IconButton(onPressed: _busy ? null : () => _deleteBatch(b), icon: const Icon(Icons.delete_outline)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
