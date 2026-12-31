import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Finds parents from the parent phone numbers saved on students. Students sharing one number belong to one parent.
/// Nothing is created until you tick the parents and confirm. Admin only.
class ParentsDetectScreen extends ConsumerStatefulWidget {
  const ParentsDetectScreen({super.key});
  @override
  ConsumerState<ParentsDetectScreen> createState() => _ParentsDetectScreenState();
}

class _ParentsDetectScreenState extends ConsumerState<ParentsDetectScreen> {
  List<Map<String, dynamic>> _groups = [];
  final Set<String> _on = {};
  final Map<String, Set<int>> _kids = {};
  final Map<String, TextEditingController> _names = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;
  Map<String, dynamic>? _result;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _names.values) {
      c.dispose();
    }
    super.dispose();
  }

  int _i(dynamic v) => v is int ? v : int.tryParse('$v') ?? 0;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parents/detect') as Map);
      final raw = d['groups'];
      _groups = raw is List ? raw.map((e) => Map<String, dynamic>.from(e as Map)).toList() : <Map<String, dynamic>>[];
      for (final c in _names.values) {
        c.dispose();
      }
      _names.clear();
      _on.clear();
      _kids.clear();
      for (final g in _groups) {
        final ph = '${g['phone']}';
        _names[ph] = TextEditingController(text: '${g['name'] ?? ''}');
        _kids[ph] = _students(g).where((s) => s['linked'] != true).map((s) => _i(s['id'])).toSet();
        if (g['status'] == 'new' || g['status'] == 'existing') _on.add(ph);
      }
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection and try again.';
    }
    if (mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> _students(Map<String, dynamic> g) {
    final raw = g['students'];
    return raw is List ? raw.map((e) => Map<String, dynamic>.from(e as Map)).toList() : <Map<String, dynamic>>[];
  }

  void _msg(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save() async {
    final out = <Map<String, dynamic>>[];
    for (final g in _groups) {
      final ph = '${g['phone']}';
      if (!_on.contains(ph)) continue;
      final ids = (_kids[ph] ?? <int>{}).toList();
      if (ids.isEmpty) continue;
      final name = _names[ph]!.text.trim();
      if (g['status'] == 'new' && name.isEmpty) {
        _msg('Type a name for $ph.');
        return;
      }
      out.add({'phone': ph, 'name': name, 'student_ids': ids});
    }
    if (out.isEmpty) {
      _msg('Tick at least one parent with a child.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Create and link parents'),
        content: Text('${out.length} parent(s) will be created or linked to their children. New accounts use the default password.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _saving = true);
    try {
      final d = await _ctrl.authed('POST', 'parents/detect/apply', body: {'groups': out});
      _result = Map<String, dynamic>.from(d as Map);
      await _load();
    } on ApiException catch (e) {
      _msg(e.message);
    } catch (_) {
      _msg('Could not save. Please try again.');
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _resultCard() {
    final r = _result!;
    final skipped = r['skipped'] is List ? (r['skipped'] as List).map((e) => '$e').toList() : <String>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Done: ${_i(r['created'])} new parent(s), ${_i(r['reused'])} existing used, ${_i(r['linked'])} child link(s).', style: const TextStyle(fontWeight: FontWeight.w700)),
          for (final s in skipped) Padding(padding: const EdgeInsets.only(top: 4), child: Text(s, style: const TextStyle(fontSize: 12))),
        ]),
      ),
    );
  }

  Widget _groupCard(Map<String, dynamic> g) {
    final ph = '${g['phone']}';
    final isNew = g['status'] == 'new';
    final on = _on.contains(ph);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Checkbox(
              value: on,
              onChanged: (v) => setState(() => v == true ? _on.add(ph) : _on.remove(ph)),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ph, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(isNew ? 'New parent' : 'Existing: ${g['parent_name'] ?? ''}', style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ]),
          if (isNew)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
              child: TextField(
                controller: _names[ph],
                decoration: const InputDecoration(labelText: 'Parent name', isDense: true),
              ),
            ),
          for (final s in _students(g))
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: s['linked'] == true ? true : (_kids[ph] ?? <int>{}).contains(_i(s['id'])),
              onChanged: s['linked'] == true
                  ? null
                  : (v) => setState(() {
                        final k = _kids.putIfAbsent(ph, () => <int>{});
                        v == true ? k.add(_i(s['id'])) : k.remove(_i(s['id']));
                      }),
              title: Text('${s['name']}'),
              subtitle: Text('${s['class'] ?? ''}${s['linked'] == true ? '  (already linked)' : ''}'),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detect parents')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ListView(padding: const EdgeInsets.all(16), children: [ErrorBox(_error!)])
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
                    children: [
                      const Text('Students who share one parent phone number belong to one parent. Tick the parents to create or link.'),
                      const SizedBox(height: 8),
                      if (_result != null) _resultCard(),
                      if (_groups.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No parents left to detect.'))),
                      for (final g in _groups) _groupCard(g),
                    ],
                  ),
                ),
      bottomNavigationBar: (_loading || _error != null || _groups.isEmpty)
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: _saving
                          ? null
                          : () => setState(() {
                                if (_on.length == _groups.length) {
                                  _on.clear();
                                } else {
                                  _on.addAll(_groups.map((g) => '${g['phone']}'));
                                }
                              }),
                      child: const Text('Tick all'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: _saving ? null : _save,
                      child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Create and link'),
                    ),
                  ),
                ]),
              ),
            ),
    );
  }
}
