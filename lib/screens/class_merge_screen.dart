import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'campus_widgets.dart' show campusMsg;
import 'rk_kit.dart';
import 'widgets.dart';

/// Remove an old or duplicate class safely (website manage-students/merge_classes.php): preview first, everything that pointed at the old class
/// moves to the class you keep, no score changes, and a merge can be undone from the list below.
class ClassMergeScreen extends ConsumerStatefulWidget {
  const ClassMergeScreen({super.key});

  @override
  ConsumerState<ClassMergeScreen> createState() => _ClassMergeScreenState();
}

class _ClassMergeScreenState extends ConsumerState<ClassMergeScreen> {
  List<Map<String, dynamic>> _classes = [], _history = [];
  Map<String, dynamic>? _plan;
  int? _src, _dst;
  bool _backup = false, _loading = true, _busy = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _maps(dynamic l) => ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _load() async {
    setState(() {
      _loading = _classes.isEmpty;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'classes/merge', query: {if (_src != null && _dst != null) ...{'src': '$_src', 'dst': '$_dst'}}) as Map);
      _classes = _maps(d['classes']);
      _history = _maps(d['history']);
      _plan = d['plan'] is Map ? Map<String, dynamic>.from(d['plan'] as Map) : null;
    } catch (e) {
      _error = campusMsg(e, 'Could not load. Check your connection.');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _post(String path, Map<String, dynamic> body, String fallback) async {
    setState(() => _busy = true);
    try {
      final r = await _ctrl.authed('POST', path, body: body);
      _say(r is Map && r['message'] != null ? '${r['message']}' : 'Done.');
      _src = null;
      _dst = null;
      _plan = null;
      _backup = false;
      await _load();
    } catch (e) {
      _say(campusMsg(e, fallback));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _merge() async {
    final p = _plan!;
    final ok = await rkConfirm(context,
        title: 'Merge and remove ${p['src']}?',
        text: 'The old class is removed and its subjects, teachers, payments and history move to the class you keep. No score is changed. You can undo it from this page.',
        action: 'Merge',
        icon: Icons.merge_type,
        danger: true);
    if (ok) await _post('classes/merge', {'src': _src, 'dst': _dst, 'backup': true}, 'The merge could not be done.');
  }

  Future<void> _undo(Map<String, dynamic> b) async {
    final ok = await rkConfirm(context,
        title: 'Undo this merge?', text: 'The class ${b['class']} comes back and its records are pointed at it again. Records changed since the merge are left as they are.', action: 'Undo', icon: Icons.undo);
    if (ok) await _post('classes/merge/undo', {'batch': b['batch']}, 'Could not undo the merge.');
  }

  List<DropdownMenuItem<int>> _items() =>
      [for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}  (${c['students']} students, id ${c['id']})', overflow: TextOverflow.ellipsis))];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final p = _plan;
    final problems = ((p?['problems'] as List?) ?? const []).map((e) => '$e').toList();
    final refs = ((p?['refs'] as List?) ?? const []).whereType<Map>().toList();
    final canMerge = p != null && p['ok'] == true && _backup && !_busy;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          const RkHeader('Merge classes', subtitle: 'Remove an old or duplicate class'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: _loading
                ? const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                : _error != null
                    ? ErrorBox(_error!)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const RkInfo('A class that was used cannot simply be deleted. This moves everything that points at it to the class you keep, without changing any score, then removes the old class.', icon: Icons.info_outline),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<int>(
                          value: _src,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'The old class to remove'),
                          items: _items(),
                          onChanged: (v) {
                            _src = v;
                            _backup = false;
                            _plan = null;
                            if (_dst != null) _load();
                            setState(() {});
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                          value: _dst,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'The class to keep'),
                          items: _items(),
                          onChanged: (v) {
                            _dst = v;
                            _backup = false;
                            _plan = null;
                            if (_src != null) _load();
                            setState(() {});
                          },
                        ),
                        if (p != null) ...[
                          const SizedBox(height: 16),
                          const RkSection('Preview'),
                          if ('${p['warning']}'.isNotEmpty) ...[RkInfo('${p['warning']}', icon: Icons.warning_amber_rounded), const SizedBox(height: 10)],
                          for (final s in problems) Padding(padding: const EdgeInsets.only(bottom: 8), child: ErrorBox(s)),
                          RkCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Will move to ${p['dst']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 8),
                              if (refs.isEmpty) Text('Nothing points at the old class.', style: t.bodySmall),
                              for (final r in refs)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 2),
                                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('${r['label']}', style: t.bodyMedium), Text('${r['n']}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800))]),
                                ),
                              const SizedBox(height: 8),
                              Text('${p['scores_under']} score(s) sit under the old class\'s subjects. They are not changed: the subjects move with them.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                            ]),
                          ),
                          if (p['ok'] == true) ...[
                            const SizedBox(height: 10),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _backup,
                              onChanged: (v) => setState(() => _backup = v ?? false),
                              title: const Text('I have taken a fresh backup of the live database just now.'),
                            ),
                            const SizedBox(height: 6),
                            RkButton('Merge and remove old class', icon: Icons.merge_type, busy: _busy, onPressed: canMerge ? _merge : null),
                          ],
                        ],
                        if (_history.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          const RkSection('Earlier merges'),
                          for (final b in _history)
                            RkCard(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Row(children: [
                                RkTile(Icons.merge_type, color: b['undone'] == true ? cs.outline : accentAt(1)),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('${b['class']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                                    Text('${b['date']}  |  ${b['moved']} records', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                  ]),
                                ),
                                b['undone'] == true ? RkPill('Undone', cs.outline) : TextButton(onPressed: _busy ? null : () => _undo(b), child: const Text('Undo')),
                              ]),
                            ),
                        ],
                      ]),
          ),
        ]),
      ),
    );
  }
}
