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

  Widget sessionField({required VoidCallback onChange}) => PickCard<int?>(
        value: sessionId,
        label: 'Session',
        icon: Icons.calendar_month_outlined,
        items: sessions.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
        onChanged: (v) {
          sessionId = v;
          final ts = termsOfSession;
          termId = ts.isNotEmpty ? _i(ts.first['id']) : null;
          onChange();
        },
      );

  Widget termField({required VoidCallback onChange}) => PickCard<int?>(
        value: termId,
        label: 'Term',
        icon: Icons.layers_outlined,
        items: termsOfSession.map((t) => DropdownMenuItem<int?>(value: _i(t['id']), child: Text('${t['name']}'))).toList(),
        onChanged: (v) {
          termId = v;
          onChange();
        },
      );
}

Widget _feHeader(BuildContext context, String title) => CurvedHeader(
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
          ]),
        ),
      ),
    );

BoxDecoration _feCard(ColorScheme cs) => BoxDecoration(
      color: cs.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
    );

Widget _fePill(ColorScheme cs, String label, bool on, VoidCallback onTap) => InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? cs.primary : cs.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: on ? cs.primary : cs.outlineVariant),
        ),
        child: Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: on ? cs.onPrimary : cs.onSurface)),
      ),
    );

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
    final cs = Theme.of(context).colorScheme;
    // The bursar can set levies but not the school fee itself.
    return DefaultTabController(
      length: _isAdmin ? 2 : 1,
      initialIndex: (widget.levies && _isAdmin) ? 1 : 0,
      child: Scaffold(
        body: Column(children: [
          _feHeader(context, widget.levies ? 'Set Up Levies' : 'Set Up Fees'),
          TabBar(
            indicatorColor: cs.primary,
            labelColor: cs.primary,
            unselectedLabelColor: cs.onSurfaceVariant,
            labelStyle: const TextStyle(fontWeight: FontWeight.w800),
            tabs: [
              if (_isAdmin) const Tab(text: 'School Fee'),
              const Tab(text: 'Levies'),
            ],
          ),
          Expanded(
            child: TabBarView(children: [
              if (_isAdmin) const _SchoolFeeTab(),
              const _LeviesTab(),
            ]),
          ),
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

  void _editFee(Map<String, dynamic> f) {
    final sec = _sections.where((x) => '${x['name']}' == '${f['section']}').toList();
    setState(() {
      _pickSections
        ..clear()
        ..addAll(sec.map((x) => _i(x['id'])));
      _amount.text = '${f['amount']}'.replaceAll(RegExp(r'\.0+$'), '');
      _allTerms = false;
    });
    _say(context, 'Change the amount above and tap Save fee.');
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
        if (_error != null) ErrorBox(_error!),
        if (sessions.isNotEmpty) ...[
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: sessionField(onChange: () { setState(() {}); _load(); })),
            const SizedBox(width: 10),
            Expanded(child: termField(onChange: () { setState(() {}); _load(); })),
          ]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: _feCard(cs),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Set a school fee', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: _sections.map((s) {
                final id = _i(s['id']);
                return _fePill(cs, '${s['name']}', _pickSections.contains(id), () => setState(() => _pickSections.contains(id) ? _pickSections.remove(id) : _pickSections.add(id)));
              }).toList()),
              const SizedBox(height: 12),
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Fee amount', prefixText: '\u20A6 ', prefixIcon: Icon(Icons.payments_outlined)),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Icon(Icons.layers_outlined, size: 20, color: cs.primary),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('Apply to all terms in this session', style: TextStyle(fontSize: 13.5))),
                  Switch(value: _allTerms, onChanged: (v) => setState(() => _allTerms = v)),
                ]),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: _busy ? null : _save, icon: const Icon(Icons.check), label: const Text('Save fee')),
            ]),
          ),
          const SizedBox(height: 18),
          Row(children: [
            const Expanded(child: Text('Fees already set', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            if (_pickDelete.isNotEmpty)
              TextButton.icon(onPressed: _busy ? null : _delete, style: TextButton.styleFrom(foregroundColor: cs.error), icon: const Icon(Icons.delete_outline), label: Text('Delete (${_pickDelete.length})')),
          ]),
          const SizedBox(height: 8),
        ],
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _fees.isEmpty && _error == null) Padding(padding: const EdgeInsets.all(16), child: Text('No school fees set for this term yet.', style: TextStyle(color: cs.onSurfaceVariant))),
        for (final f in _fees)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
            decoration: _feCard(cs),
            child: Row(children: [
              Checkbox(
                value: _pickDelete.contains(_i(f['id'])),
                onChanged: (v) => setState(() => v == true ? _pickDelete.add(_i(f['id'])) : _pickDelete.remove(_i(f['id']))),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: const Color(0xFF1E9E5A).withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.description_outlined, color: Color(0xFF1E9E5A), size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${f['section']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('${f['term']}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                ]),
              ),
              Text(naira(f['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
              IconButton(onPressed: _busy ? null : () => _editFee(f), icon: Icon(Icons.edit_outlined, color: cs.primary, size: 20)),
            ]),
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

  static const _levyColors = [Color(0xFFE5484D), Color(0xFF2F6FED), Color(0xFF1E9E5A), Color(0xFFE08A00), Color(0xFF6C4DD8)];
  static const _levyIcons = [Icons.favorite_outline, Icons.science_outlined, Icons.description_outlined, Icons.badge_outlined, Icons.star_outline];

  Future<void> _addDialog() async {
    _newName.clear();
    final cs = Theme.of(context).colorScheme;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.add, color: cs.primary),
              ),
              const SizedBox(width: 12),
              const Expanded(child: Text('Add levy', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 16),
            TextField(
              controller: _newName,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Levy name', hintText: 'For example, Sports'),
            ),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add'))),
            ]),
          ]),
        ),
      ),
    );
    if (go == true) await _add();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
        if (_error != null) ErrorBox(_error!),
        if (sessions.isNotEmpty) ...[
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 4, child: sessionField(onChange: () { setState(() {}); _load(); })),
            const SizedBox(width: 8),
            Expanded(flex: 4, child: termField(onChange: () { setState(() {}); _load(); })),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: PickCard<int?>(
                value: _sectionId,
                label: 'Section',
                icon: Icons.account_tree_outlined,
                items: _sections.map((s) => DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))).toList(),
                onChanged: (v) { setState(() => _sectionId = v); _load(); },
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: _feCard(cs),
            child: Row(children: [
              Icon(Icons.school_outlined, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(child: Text('School fee (set in the other tab)', style: TextStyle(fontSize: 13.5, color: cs.onSurfaceVariant))),
              Text(naira(_tuition), style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [
            const Expanded(child: Text('Levies / Extra Fees', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: _busy ? null : _addDialog,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add levy'),
            ),
          ]),
          const SizedBox(height: 10),
        ],
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _levies.isEmpty && _error == null && sessions.isNotEmpty)
          Padding(padding: const EdgeInsets.all(16), child: Text('No levies yet. Tap Add levy.', style: TextStyle(color: cs.onSurfaceVariant))),
        for (var i = 0; i < _levies.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: _feCard(cs),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: _levyColors[i % 5].withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
                child: Icon(_levyIcons[i % 5], color: _levyColors[i % 5], size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text('${_levies[i]['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
              SizedBox(
                width: 112,
                child: TextField(
                  controller: _ctl[_i(_levies[i]['id'])],
                  onChanged: (_) => setState(() {}),
                  textAlign: TextAlign.right,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(prefixText: '\u20A6 ', hintText: '0', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 11)),
                ),
              ),
              IconButton(onPressed: _busy ? null : () => _remove(_levies[i]), icon: Icon(Icons.delete_outline, color: cs.onSurfaceVariant, size: 21)),
            ]),
          ),
        if (_levies.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Icon(Icons.functions, color: cs.primary),
              const SizedBox(width: 10),
              const Expanded(child: Text('Fresh student total', style: TextStyle(fontWeight: FontWeight.w600))),
              Text(naira(_tuition + _levyTotal), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ]),
          ),
          const SizedBox(height: 8),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Apply to all sections'), subtitle: const Text('Use these prices for every section'), value: _allSections, onChanged: (v) => setState(() => _allSections = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Apply to all terms'), subtitle: const Text('Every term in this session'), value: _allTerms, onChanged: (v) => setState(() => _allTerms = v)),
          const SizedBox(height: 10),
          FilledButton.icon(onPressed: _busy ? null : _save, icon: const Icon(Icons.check), label: const Text('Save levy prices')),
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
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _feHeader(context, 'Assign Fees'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              if (_error != null) ErrorBox(_error!),
              if (sessions.isNotEmpty) ...[
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 4, child: sessionField(onChange: () { setState(() {}); _load(); })),
                  const SizedBox(width: 8),
                  Expanded(flex: 4, child: termField(onChange: () { setState(() {}); _load(); })),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: PickCard<int?>(
                      value: _classId,
                      label: 'Class',
                      icon: Icons.groups_outlined,
                      items: classes.map((c) => DropdownMenuItem<int?>(value: _i(c['id']), child: Text('${c['name']}'))).toList(),
                      onChanged: (v) { setState(() => _classId = v); _load(); },
                    ),
                  ),
                ]),
                const SizedBox(height: 16),
                const Text('New Extra Fee', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                TextField(controller: _title, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Fee name (e.g. Excursion)', prefixIcon: Icon(Icons.description_outlined))),
                const SizedBox(height: 10),
                TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(hintText: 'Amount (\u20A6)', prefixIcon: Icon(Icons.functions))),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => setState(() => _wholeClass = true),
                      child: Container(
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: _wholeClass ? cs.primary : cs.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: _wholeClass ? cs.primary : cs.outlineVariant)),
                        child: Text('Whole class', style: TextStyle(fontWeight: FontWeight.w800, color: _wholeClass ? cs.onPrimary : cs.onSurface)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => setState(() => _wholeClass = false),
                      child: Container(
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: !_wholeClass ? cs.primary : cs.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: !_wholeClass ? cs.primary : cs.outlineVariant)),
                        child: Text('Chosen students', style: TextStyle(fontWeight: FontWeight.w800, color: !_wholeClass ? cs.onPrimary : cs.onSurface)),
                      ),
                    ),
                  ),
                ]),
                if (!_wholeClass) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: Text('${_picked.length} of ${_students.length} selected', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))),
                    TextButton(
                      onPressed: () => setState(() {
                        if (_picked.length == _students.length) { _picked.clear(); } else { _picked..clear()..addAll(_students.map((s) => _i(s['id']))); }
                      }),
                      child: Text(_picked.length == _students.length ? 'Clear all' : 'Select all'),
                    ),
                  ]),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 320),
                    decoration: _feCard(cs),
                    child: ListView(shrinkWrap: true, children: [
                      for (final s in _students)
                        CheckboxListTile(
                          dense: true,
                          value: _picked.contains(_i(s['id'])),
                          onChanged: (v) => setState(() => v == true ? _picked.add(_i(s['id'])) : _picked.remove(_i(s['id']))),
                          title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: (s['reg_number'] ?? '').toString().isEmpty ? null : Text('${s['reg_number']}'),
                        ),
                    ]),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(onPressed: _busy ? null : _assign, icon: const Icon(Icons.add), label: const Text('Assign Fee')),
                const SizedBox(height: 22),
                const Text('Already assigned in this class', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
              ],
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _batches.isEmpty && _error == null)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
                  decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(20)),
                  child: Column(children: [
                    Icon(Icons.fact_check_outlined, size: 40, color: cs.primary),
                    const SizedBox(height: 10),
                    Text('No extra fees assigned for this term.', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
                  ]),
                ),
              for (final b in _batches)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                  decoration: _feCard(cs),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${b['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text('${naira(b['amount'] as num)} · ${b['count']} student(s)', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                      ]),
                    ),
                    IconButton(onPressed: _busy ? null : () => _editBatch(b), icon: Icon(Icons.edit_outlined, color: cs.primary, size: 20)),
                    IconButton(onPressed: _busy ? null : () => _deleteBatch(b), icon: Icon(Icons.delete_outline, color: cs.error, size: 20)),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
