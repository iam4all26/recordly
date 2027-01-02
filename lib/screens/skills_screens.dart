import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'score_lock_banner.dart' show showResultsLockedDialog;
import 'rk_kit.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

const _typeLabel = {'affective': 'Character traits', 'psychomotor': 'Practical skills'};

// ------------------------------------------------------------------ Rate students

class SkillsScreen extends ConsumerStatefulWidget {
  const SkillsScreen({super.key});

  @override
  ConsumerState<SkillsScreen> createState() => _SkillsScreenState();
}

class _SkillsScreenState extends ConsumerState<SkillsScreen> {
  // true when the administrator has locked this class for the term
  bool _locked = false;
  String? _lockMsg;
  List<Map<String, dynamic>> _sessions = [], _terms = [], _classes = [], _domains = [], _students = [];
  int? _sid, _tid, _cid;
  bool _canPick = false, _loading = true, _loadingClass = false;
  String? _error;
  final _q = TextEditingController();

  AppController get _ctrl => ref.read(appProvider.notifier);
  bool get _isAdmin => (ref.read(appProvider).profile?.roles ?? const <String>[]).contains('admin');

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  String _nameOf(List<Map<String, dynamic>> l, int? id) {
    for (final e in l) {
      if (_i(e['id']) == id) return '${e['name']}';
    }
    return '';
  }

  Future<void> _init({int? sessionId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'results/options', query: {'feature': 'scores', if (sessionId != null) 'session_id': sessionId}) as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _classes = _maps(d['classes']);
      _canPick = d['can_pick_period'] == true;
      _sid = _i(d['session_id']);
      if (_tid == null || !_terms.any((t) => _i(t['id']) == _tid)) {
        final cur = _i((d['current'] as Map)['term_id']);
        _tid = _terms.any((t) => _i(t['id']) == cur) ? cur : (_terms.isNotEmpty ? _i(_terms.first['id']) : null);
      }
      if (_cid != null && !_classes.any((c) => _i(c['id']) == _cid)) _cid = null;
      if (_cid == null && _classes.length == 1) _cid = _i(_classes.first['id']);
      if (_cid != null) await _fetch();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetch() async {
    if (_cid == null) return;
    setState(() => _loadingClass = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'domains/ratings', query: {'class_id': _cid, if (_canPick) 'session_id': _sid, if (_canPick) 'term_id': _tid}) as Map);
      _domains = _maps(d['domains']);
      _students = _maps(d['students']);
      _locked = d['locked'] == true;
      _lockMsg = d['lock_message']?.toString();
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loadingClass = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final q = _q.text.trim().toLowerCase();
    final shown = _students.where((s) => q.isEmpty || '${s['name']}'.toLowerCase().contains(q)).toList();
    final total = _students.length;
    final rated = _domains.isEmpty ? 0 : _students.where((s) => (s['ratings'] as Map).length >= _domains.length).length;
    final pct = total == 0 ? 0 : (rated * 100 / total).round();
    final info = [
      _nameOf(_classes, _cid),
      [
        _nameOf(_terms, _tid),
        if (_nameOf(_sessions, _sid).isNotEmpty) '(${_nameOf(_sessions, _sid)})',
      ].where((e) => e.isNotEmpty).join(' '),
    ].where((e) => e.isNotEmpty).join(' \u2022 ');
    return Scaffold(
      body: Column(children: [
        RkHeader(
          'Skills and behaviour',
          subtitle: 'Rate character traits and practical skills for students.',
          trailing: _isAdmin
              ? Material(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ManageTraitsScreen()));
                      _fetch();
                    },
                    child: const SizedBox(width: 44, height: 44, child: Icon(Icons.tune, color: Colors.white)),
                  ),
                )
              : null,
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _init(sessionId: _sid),
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
              if (_canPick) ...[
                PickCard<int>(
                  label: 'Session',
                  icon: Icons.calendar_month_outlined,
                  value: _sid,
                  items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
                  onChanged: (v) {
                    _tid = null;
                    _students = [];
                    _init(sessionId: v);
                  },
                ),
                const SizedBox(height: 10),
                PickCard<int>(
                  label: 'Term',
                  icon: Icons.layers_outlined,
                  value: _tid,
                  items: [for (final s in _terms) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
                  onChanged: (v) {
                    setState(() {
                      _tid = v;
                      _students = [];
                    });
                    _fetch();
                  },
                ),
                const SizedBox(height: 10),
              ],
              PickCard<int>(
                label: 'Class',
                icon: Icons.groups_outlined,
                value: _cid,
                items: [for (final c in _classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
                onChanged: (v) {
                  setState(() {
                    _cid = v;
                    _students = [];
                  });
                  _fetch();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 10)],
              if (_loading || _loadingClass) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _classes.isEmpty && _error == null) const RkEmpty('You have no class to rate.', icon: Icons.groups_outlined),
              if (!_loading && !_loadingClass && _cid != null && _domains.isEmpty && _error == null)
                const RkEmpty('No traits are active yet. An admin can add them under Manage traits.', icon: Icons.checklist_rtl),
              if (!_loadingClass && _domains.isNotEmpty) ...[
                RkCard(
                  child: Row(children: [
                    _stat(Icons.groups_outlined, '$total', 'Students'),
                    Container(width: 1, height: 44, color: cs.outlineVariant.withValues(alpha: 0.6), margin: const EdgeInsets.symmetric(horizontal: 14)),
                    _stat(Icons.fact_check_outlined, '$rated', 'Rated'),
                    const Spacer(),
                    SizedBox(
                      width: 70,
                      height: 70,
                      child: Stack(alignment: Alignment.center, children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: pct / 100,
                            strokeWidth: 7,
                            backgroundColor: cs.outlineVariant.withValues(alpha: 0.5),
                          ),
                        ),
                        Text('$pct%', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ]),
                ),
                TextField(
                  controller: _q,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(hintText: 'Search student...', prefixIcon: Icon(Icons.search, color: cs.primary)),
                ),
                const SizedBox(height: 12),
                if (shown.isEmpty) const RkEmpty('No student found.', icon: Icons.person_search_outlined),
                for (final s in shown)
                  RkCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    onTap: () async {
                      final saved = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
                        builder: (_) => RateStudentScreen(classId: _cid!, sessionId: _canPick ? _sid : null, termId: _canPick ? _tid : null, student: s, domains: _domains, info: info, locked: _locked, lockMessage: _lockMsg),
                      ));
                      if (saved == true) _fetch();
                    },
                    child: Row(children: [
                      PersonAvatar(name: '${s['name']}', radius: 24, studentId: int.tryParse('${s['id']}')),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${s['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5)),
                          Text('${(s['ratings'] as Map).length} of ${_domains.length} rated', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        ]),
                      ),
                      Icon(Icons.chevron_right, color: cs.primary),
                    ]),
                  ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _stat(IconData icon, String value, String label) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      RkTile(icon, size: 34),
      const SizedBox(height: 6),
      Text(value, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      Text(label, style: t.bodySmall),
    ]);
  }
}

class RateStudentScreen extends ConsumerStatefulWidget {
  final int classId;
  final int? sessionId, termId;
  final Map<String, dynamic> student;
  final List<Map<String, dynamic>> domains;
  final String info;
  const RateStudentScreen({super.key, required this.classId, this.sessionId, this.termId, required this.student, required this.domains, this.info = '', this.locked = false, this.lockMessage});
  final bool locked;
  final String? lockMessage;

  @override
  ConsumerState<RateStudentScreen> createState() => _RateStudentScreenState();
}

class _RateStudentScreenState extends ConsumerState<RateStudentScreen> {
  late final Map<int, int?> _r;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final have = Map<String, dynamic>.from(widget.student['ratings'] as Map);
    _r = {for (final d in widget.domains) _i(d['id']): have['${d['id']}'] == null ? null : _i(have['${d['id']}'])};
  }

  Future<void> _save() async {
    if (widget.locked) {
      showResultsLockedDialog(context, widget.lockMessage);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(appProvider.notifier).authed('POST', 'domains/ratings/save', body: {
        'class_id': widget.classId,
        if (widget.sessionId != null) 'session_id': widget.sessionId,
        if (widget.termId != null) 'term_id': widget.termId,
        'ratings': {
          '${widget.student['id']}': {for (final e in _r.entries) '${e.key}': e.value}
        },
      });
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _chip(int domainId, int n) {
    final cs = Theme.of(context).colorScheme;
    final on = _r[domainId] == n;
    return GestureDetector(
      onTap: () {
        if (widget.locked) {
          showResultsLockedDialog(context, widget.lockMessage);
          return;
        }
        setState(() => _r[domainId] = on ? null : n);
      },
      child: Container(
        width: 34,
        height: 34,
        margin: const EdgeInsets.only(left: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? cs.primary : cs.surface,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: on ? cs.primary : cs.outlineVariant),
        ),
        child: Text('$n', style: TextStyle(fontWeight: FontWeight.w800, color: on ? cs.onPrimary : cs.onSurface)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    const types = ['affective', 'psychomotor'];
    const icons = {'affective': Icons.people_outline, 'psychomotor': Icons.science_outlined};
    final done = _r.values.where((v) => v != null).length;
    return Scaffold(
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: RkButton('Save ratings', icon: Icons.check, busy: _saving, onPressed: _save),
        ),
      ),
      body: Column(children: [
        RkHeader('${widget.student['name']}', subtitle: "Rate the student's character traits and practical skills."),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            RkCard(
              child: Row(children: [
                PersonAvatar(name: '${widget.student['name']}', radius: 24, studentId: int.tryParse('${widget.student['id']}')),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${widget.student['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (widget.info.isNotEmpty) Text(widget.info, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
                  child: Column(children: [
                    Text('$done/${_r.length}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
                    Text('Rated', style: t.labelSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ]),
            ),
            const RkInfo('5 Excellent, 4 Very good, 3 Good, 2 Fair, 1 Poor. Tap a chosen rating again to clear it.', icon: Icons.info_outline),
            const SizedBox(height: 14),
            for (final type in types)
              if (widget.domains.any((d) => d['type'] == type)) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    Icon(icons[type], color: cs.primary),
                    const SizedBox(width: 10),
                    Text(_typeLabel[type]!, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                ),
                const SizedBox(height: 4),
                for (final d in widget.domains.where((d) => d['type'] == type))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4)))),
                    child: Row(children: [
                      Expanded(child: Text('${d['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                      for (var n = 5; n >= 1; n--) _chip(_i(d['id']), n),
                    ]),
                  ),
                const SizedBox(height: 14),
              ],
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Manage traits (admin)

class ManageTraitsScreen extends ConsumerStatefulWidget {
  const ManageTraitsScreen({super.key});

  @override
  ConsumerState<ManageTraitsScreen> createState() => _ManageTraitsScreenState();
}

class _ManageTraitsScreenState extends ConsumerState<ManageTraitsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  int _tab = 0;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'domains') as Map);
      _rows = _maps(d['domains']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _act(String path, Map<String, dynamic> body) async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      if (mounted) _say(context, '${d['message']}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    final r = await showAppSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TraitForm(row: row, defaultType: _tab == 0 ? 'affective' : 'psychomotor'),
    );
    if (r != null) await _act('domains/save', {if (row != null) 'id': _i(row['id']), 'name': r['name'], 'type': r['type']});
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final ok = await rkConfirm(context,
        title: 'Delete trait?', text: 'Delete "${row['name']}" permanently? This cannot be undone.', action: 'Delete', icon: Icons.delete_outline, danger: true);
    if (ok) await _act('domains/delete', {'id': _i(row['id'])});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    const types = ['affective', 'psychomotor'];
    int count(String type) => _rows.where((r) => r['type'] == type).length;
    final shown = _rows.where((r) => r['type'] == types[_tab]).toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(Icons.add),
        label: const Text('Add trait', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Column(children: [
        const RkHeader('Manage traits', subtitle: 'Add, edit or disable the traits used on report cards.'),
        RkPillTabs(
          labels: ['Character traits (${count('affective')})', 'Practical skills (${count('psychomotor')})'],
          index: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
        Expanded(
          child: SwipeTabs(index: _tab, count: 2, onChanged: (i) => setState(() => _tab = i), child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && shown.isEmpty && _error == null) const RkEmpty('Nothing here yet. Tap Add trait.', icon: Icons.checklist_rtl),
              for (final r in shown)
                RkCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['name']}',
                            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16, decoration: r['active'] == true ? null : TextDecoration.lineThrough)),
                        Text(r['active'] == true ? 'In use on report cards' : 'Disabled', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      ]),
                    ),
                    Switch(value: r['active'] == true, onChanged: (_) => _act('domains/toggle', {'id': _i(r['id'])})),
                    PopupMenuButton<String>(
                      shape: rkMenuShape(),
                      onSelected: (v) {
                        if (v == 'edit') _edit(r);
                        if (v == 'delete') _delete(r);
                      },
                      itemBuilder: (c) => [
                        rkMenuItem(context, 'edit', Icons.edit_outlined, 'Edit'),
                        if (r['in_use'] != true) rkMenuItem(context, 'delete', Icons.delete_outline, 'Delete', danger: true),
                      ],
                    ),
                  ]),
                ),
            ]),
          )),
        ),
      ]),
    );
  }
}

class _TraitForm extends StatefulWidget {
  final Map<String, dynamic>? row;
  final String defaultType;
  const _TraitForm({this.row, required this.defaultType});

  @override
  State<_TraitForm> createState() => _TraitFormState();
}

class _TraitFormState extends State<_TraitForm> {
  late final TextEditingController _name = TextEditingController(text: widget.row == null ? '' : '${widget.row!['name']}');
  late String _type = widget.row == null ? widget.defaultType : '${widget.row!['type']}';
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) return setState(() => _problem = 'Enter the name.');
    Navigator.pop(context, {'name': _name.text.trim(), 'type': _type});
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.row != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          RkSheetTop(edit ? Icons.edit_outlined : Icons.add, edit ? 'Edit trait' : 'Add trait'),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: rkDeco(context, 'Name *', Icons.edit_note_outlined, hint: 'e.g. Teamwork'),
          ),
          const SizedBox(height: 12),
          PickCard<String>(
            label: 'Type',
            icon: _type == 'affective' ? Icons.people_outline : Icons.science_outlined,
            value: _type,
            items: [for (final e in _typeLabel.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
          const SizedBox(height: 22),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
            const SizedBox(width: 12),
            Expanded(child: RkButton('Save', icon: Icons.check, onPressed: _save)),
          ]),
        ]),
      ),
    );
  }
}
