import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'campus_widgets.dart' show campusMsg;
import 'score_lock_banner.dart';

/// Admin: lock a term's scores, skills and behaviour (whole school or chosen classes) until unlocked.
class ScoreLockScreen extends ConsumerStatefulWidget {
  const ScoreLockScreen({super.key});

  @override
  ConsumerState<ScoreLockScreen> createState() => _ScoreLockScreenState();
}

class _ScoreLockScreenState extends ConsumerState<ScoreLockScreen> {
  Map<String, dynamic>? _d;
  int? _termId, _sessionId;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ref.read(appProvider.notifier).authed('GET', 'scorelock/status', query: {
        if (_termId != null) 'term_id': '$_termId',
        if (_sessionId != null) 'session_id': '$_sessionId',
      });
      _d = Map<String, dynamic>.from(r as Map);
      _termId = (_d!['term_id'] as num?)?.toInt();
      _sessionId = (_d!['session_id'] as num?)?.toInt();
    } catch (e) {
      _error = campusMsg(e, 'Could not load the lock settings.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _set(int classId, String label, bool lock) async {
    if (lock) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Lock results?'),
          content: Text('Nobody, including you, will be able to add or change scores, skills or behaviour for $label until you unlock it.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Lock')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(appProvider.notifier).authed('POST', 'scorelock/set', body: {
        'class_id': classId,
        'locked': lock,
        'term_id': _termId,
        'session_id': _sessionId,
      });
      ref.invalidate(scoreLockBannerProvider);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(campusMsg(e, 'Could not change the lock.'))));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = _d;
    final terms = d == null ? <Map<String, dynamic>>[] : ((d['terms'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final classes = d == null ? <Map<String, dynamic>>[] : ((d['classes'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final school = d?['school_locked'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Lock results')),
      body: _loading && d == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && d == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _load, child: const Text('Try again')),
                    ]),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Text(
                      'While a term is locked, nobody (including you) can add or change scores, skills or behaviour for it. Unlock it here when changes are needed.',
                      style: TextStyle(color: cs.onSurfaceVariant, height: 1.35),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<int>(
                      value: terms.any((t) => t['id'] == _termId) ? _termId : null,
                      decoration: const InputDecoration(labelText: 'Term', border: OutlineInputBorder()),
                      items: [
                        for (final t in terms)
                          DropdownMenuItem<int>(
                            value: (t['id'] as num).toInt(),
                            child: Text('${t['session']} - ${t['name']}${t['current'] == true ? ' (current)' : ''}', overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) {
                              if (v == null) return;
                              final t = terms.firstWhere((x) => x['id'] == v);
                              _termId = v;
                              _sessionId = (t['session_id'] as num).toInt();
                              _load();
                            },
                    ),
                    const SizedBox(height: 14),
                    Card(
                      color: school ? cs.errorContainer : null,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(children: [
                          Icon(school ? Icons.lock : Icons.lock_open, color: school ? cs.onErrorContainer : cs.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Whole school', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: school ? cs.onErrorContainer : null)),
                              const SizedBox(height: 2),
                              Text(
                                school ? 'Locked${(d?['locked_by'] ?? '').toString().isEmpty ? '' : ' by ${d!['locked_by']}'}' : 'Open: scores can be changed',
                                style: TextStyle(color: school ? cs.onErrorContainer : cs.onSurfaceVariant, fontSize: 13),
                              ),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 44), backgroundColor: school ? Colors.green.shade700 : cs.error),
                            onPressed: _busy ? null : () => _set(0, 'the whole school', !school),
                            child: Text(school ? 'Unlock' : 'Lock'),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('Classes', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    if (school)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('The whole school is locked, so every class is locked too.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                      ),
                    const SizedBox(height: 8),
                    for (final c in classes)
                      Card(
                        child: ListTile(
                          leading: Icon((school || c['locked'] == true) ? Icons.lock : Icons.lock_open, color: (school || c['locked'] == true) ? cs.error : cs.onSurfaceVariant),
                          title: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text((school || c['locked'] == true) ? 'Locked' : 'Open'),
                          trailing: school
                              ? null
                              : Switch(
                                  value: c['locked'] == true,
                                  onChanged: _busy ? null : (v) => _set((c['id'] as num).toInt(), '${c['name']}', v),
                                ),
                        ),
                      ),
                  ]),
                ),
    );
  }
}
