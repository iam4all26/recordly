import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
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
  List<Map<String, dynamic>> _sessions = [], _terms = [], _classes = [], _domains = [], _students = [];
  int? _sid, _tid, _cid;
  bool _canPick = false, _loading = true, _loadingClass = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);
  bool get _isAdmin => (ref.read(appProvider).profile?.roles ?? const <String>[]).contains('admin');

  @override
  void initState() {
    super.initState();
    _init();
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
    return Scaffold(
      appBar: AppBar(title: const Text('Skills and behaviour'), actions: [
        if (_isAdmin)
          IconButton(
            tooltip: 'Manage traits',
            icon: const Icon(Icons.tune),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ManageTraitsScreen()));
              _fetch();
            },
          ),
      ]),
      body: RefreshIndicator(
        onRefresh: () => _init(sessionId: _sid),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_canPick) ...[
            PickField<int>(
              value: _sid,
              decoration: const InputDecoration(labelText: 'Session'),
              items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
              onChanged: (v) {
                _tid = null;
                _students = [];
                _init(sessionId: v);
              },
            ),
            const SizedBox(height: 10),
            PickField<int>(
              value: _tid,
              decoration: const InputDecoration(labelText: 'Term'),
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
          PickField<int>(
            value: _cid,
            decoration: const InputDecoration(labelText: 'Class'),
            items: [for (final c in _classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
            onChanged: (v) {
              setState(() {
                _cid = v;
                _students = [];
              });
              _fetch();
            },
          ),
          const SizedBox(height: 12),
          if (_error != null) ErrorBox(_error!),
          if (_loading || _loadingClass) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _classes.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('You have no class to rate.'))),
          if (!_loading && !_loadingClass && _cid != null && _domains.isEmpty && _error == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No traits are active yet. An admin can add them under Manage traits.'))),
          if (!_loadingClass && _domains.isNotEmpty)
            for (final s in _students)
              Card(
                child: ListTile(
                  onTap: () async {
                    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
                      builder: (_) => RateStudentScreen(classId: _cid!, sessionId: _canPick ? _sid : null, termId: _canPick ? _tid : null, student: s, domains: _domains),
                    ));
                    if (saved == true) _fetch();
                  },
                  title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${(s['ratings'] as Map).length} of ${_domains.length} rated'),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
        ]),
      ),
    );
  }
}

class RateStudentScreen extends ConsumerStatefulWidget {
  final int classId;
  final int? sessionId, termId;
  final Map<String, dynamic> student;
  final List<Map<String, dynamic>> domains;
  const RateStudentScreen({super.key, required this.classId, this.sessionId, this.termId, required this.student, required this.domains});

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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final types = ['affective', 'psychomotor'];
    return Scaffold(
      appBar: AppBar(title: Text('${widget.student['name']}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('5 Excellent, 4 Very good, 3 Good, 2 Fair, 1 Poor. Tap a chosen rating again to clear it.', style: t.bodySmall),
        const SizedBox(height: 8),
        for (final type in types) ...[
          if (widget.domains.any((d) => d['type'] == type)) ...[
            const SizedBox(height: 8),
            Text(_typeLabel[type]!, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            for (final d in widget.domains.where((d) => d['type'] == type))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${d['name']}'),
                  const SizedBox(height: 4),
                  Wrap(spacing: 8, children: [
                    for (var n = 5; n >= 1; n--)
                      ChoiceChip(
                        label: Text('$n'),
                        selected: _r[_i(d['id'])] == n,
                        onSelected: (_) => setState(() => _r[_i(d['id'])] = _r[_i(d['id'])] == n ? null : n),
                      ),
                  ]),
                ]),
              ),
          ],
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save ratings')),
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
    final name = TextEditingController(text: row == null ? '' : '${row['name']}');
    String type = row == null ? 'affective' : '${row['type']}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(row == null ? 'Add trait' : 'Edit trait'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 12),
            PickField<String>(
              value: type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [for (final e in _typeLabel.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => set(() => type = v ?? type),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    final text = name.text.trim();
    name.dispose();
    if (ok == true) await _act('domains/save', {if (row != null) 'id': _i(row['id']), 'name': text, 'type': type});
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete trait?'),
        content: Text('Delete "${row['name']}" permanently? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await _act('domains/delete', {'id': _i(row['id'])});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage traits')),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('Add trait')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No traits yet. Tap Add trait.'))),
          for (final type in ['affective', 'psychomotor']) ...[
            if (_rows.any((r) => r['type'] == type)) ...[
              Padding(padding: const EdgeInsets.only(top: 8, bottom: 6), child: Text(_typeLabel[type]!, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
              for (final r in _rows.where((r) => r['type'] == type))
                Card(
                  child: ListTile(
                    title: Text('${r['name']}', style: TextStyle(fontWeight: FontWeight.w700, decoration: r['active'] == true ? null : TextDecoration.lineThrough)),
                    subtitle: Text(r['active'] == true ? 'In use on report cards' : 'Disabled'),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'edit') _edit(r);
                        if (v == 'toggle') _act('domains/toggle', {'id': _i(r['id'])});
                        if (v == 'delete') _delete(r);
                      },
                      itemBuilder: (c) => [
                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'toggle', child: Text(r['active'] == true ? 'Disable' : 'Enable')),
                        if (r['in_use'] != true) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ]),
      ),
    );
  }
}
