import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Standard header: back tile, title, subtitle and a large faint icon.
Widget _pmHeader(BuildContext context, String title, String subtitle, IconData icon) {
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
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

/// Passport Manager: every student of a session, with a camera tap to add or replace the passport and a delete button.
class PassportManagerScreen extends ConsumerStatefulWidget {
  const PassportManagerScreen({super.key});

  @override
  ConsumerState<PassportManagerScreen> createState() => _PassportManagerScreenState();
}

class _PassportManagerScreenState extends ConsumerState<PassportManagerScreen> {
  bool _loading = true;
  String? _error;
  int? _sessionId;
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _classes = [];
  int? _classId; // null = every class
  String _filter = 'all'; // all, with, missing
  String _q = '';
  final Set<int> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref
          .read(appProvider.notifier)
          .authed('GET', 'passports', query: {if (_sessionId != null) 'session_id': _sessionId}) as Map);
      _sessions = _maps(d['sessions']);
      _sessionId = (d['session_id'] as num?)?.toInt();
      _classes = _maps(d['classes']).map((c) {
        c['students'] = _maps(c['students']);
        return c;
      }).toList();
      if (_classId != null && !_classes.any((c) => (c['id'] as num).toInt() == _classId)) _classId = null;
    } on ApiException catch (e) {
      _error = e.isNetwork ? 'No connection. Check your internet and try again.' : e.message;
    } catch (_) {
      _error = 'Could not load. Please try again.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _upload(Map<String, dynamic> s) async {
    final id = (s['id'] as num).toInt();
    final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) {
      _snack('That picture could not be read. Try another one.');
      return;
    }
    if (bytes.length >= 10000000) {
      _snack('The picture is too large. Choose a smaller one.');
      return;
    }
    setState(() => _busy.add(id));
    try {
      final d = await ref.read(appProvider.notifier).authedUpload('passports/upload',
          fileField: 'file', bytes: bytes, filename: f.name, fields: {'student_id': '$id'});
      ref.invalidate(photoBookProvider);
      if (mounted) setState(() => s['photo_url'] = (d as Map)['photo_url']);
      _snack('Passport saved.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  Future<void> _delete(Map<String, dynamic> s) async {
    final id = (s['id'] as num).toInt();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete passport?'),
        content: Text('Delete the passport of ${s['name']}? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy.add(id));
    try {
      await ref.read(appProvider.notifier).authed('POST', 'passports/delete', body: {'student_id': id});
      ref.invalidate(photoBookProvider);
      if (mounted) setState(() => s['photo_url'] = null);
      _snack('Passport deleted.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  List<Map<String, dynamic>> _visible() {
    final out = <Map<String, dynamic>>[];
    final q = _q.trim().toLowerCase();
    for (final c in _classes) {
      if (_classId != null && (c['id'] as num).toInt() != _classId) continue;
      for (final s in (c['students'] as List).cast<Map<String, dynamic>>()) {
        final has = s['photo_url'] != null;
        if (_filter == 'with' && !has) continue;
        if (_filter == 'missing' && has) continue;
        if (q.isNotEmpty && !'${s['name']}'.toLowerCase().contains(q) && !'${s['reg_number']}'.toLowerCase().contains(q)) continue;
        out.add({...s, '_ref': s, 'class_name': c['name']});
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    var total = 0, have = 0;
    for (final c in _classes) {
      for (final s in (c['students'] as List).cast<Map<String, dynamic>>()) {
        total++;
        if (s['photo_url'] != null) have++;
      }
    }
    final rows = _loading || _error != null ? <Map<String, dynamic>>[] : _visible();
    return Scaffold(
      body: Column(children: [
        _pmHeader(context, 'Passport manager', 'Add or replace student passports', Icons.person_pin),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ListView(padding: const EdgeInsets.all(16), children: [
                      ErrorBox(_error!),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
                    ])
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                        if (_sessions.isNotEmpty)
                          PickField<int>(
                            value: _sessionId,
                            decoration: const InputDecoration(labelText: 'Academic session'),
                            items: [for (final s in _sessions) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
                            onChanged: (v) {
                              if (v == null || v == _sessionId) return;
                              _sessionId = v;
                              _load();
                            },
                          ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('$have of $total students have a passport', style: const TextStyle(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(minHeight: 8, value: total == 0 ? 0 : have / total),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by name or reg number'),
                          onChanged: (v) => setState(() => _q = v),
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(children: [
                            ChoiceChip(label: const Text('All classes'), selected: _classId == null, onSelected: (_) => setState(() => _classId = null)),
                            for (final c in _classes) ...[
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text('${c['name']} (${(c['students'] as List).length})'),
                                selected: _classId == (c['id'] as num).toInt(),
                                onSelected: (_) => setState(() => _classId = (c['id'] as num).toInt()),
                              ),
                            ],
                          ]),
                        ),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, children: [
                          for (final f in const [['all', 'All'], ['with', 'With passport'], ['missing', 'Missing passport']])
                            FilterChip(label: Text(f[1]), selected: _filter == f[0], onSelected: (_) => setState(() => _filter = f[0])),
                        ]),
                        const SizedBox(height: 10),
                        if (rows.isEmpty)
                          const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No students found.')))
                        else
                          for (final r in rows) _studentCard(r),
                      ]),
                    ),
        ),
      ]),
    );
  }

  Widget _studentCard(Map<String, dynamic> r) {
    final cs = Theme.of(context).colorScheme;
    final s = r['_ref'] as Map<String, dynamic>;
    final id = (s['id'] as num).toInt();
    final has = s['photo_url'] != null;
    final busy = _busy.contains(id);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(children: [
        InkWell(
          borderRadius: BorderRadius.circular(40),
          onTap: busy ? null : () => _upload(s),
          child: Stack(children: [
            PersonAvatar(name: '${s['name']}', radius: 30, photoUrl: s['photo_url'] as String?, zoomable: false), // tapping here uploads a new passport
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(color: has ? Colors.green.shade600 : cs.outline, shape: BoxShape.circle, border: Border.all(color: cs.surface, width: 2)),
                child: Icon(has ? Icons.check : Icons.priority_high, size: 13, color: Colors.white),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text([r['class_name'], s['reg_number']].where((e) => '$e'.isNotEmpty).join('  |  '),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ]),
        ),
        if (busy)
          const Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4)))
        else ...[
          IconButton(tooltip: has ? 'Replace passport' : 'Add passport', onPressed: () => _upload(s), icon: Icon(Icons.photo_camera_outlined, color: cs.primary)),
          if (has) IconButton(tooltip: 'Delete passport', onPressed: () => _delete(s), icon: Icon(Icons.delete_outline, color: cs.error)),
        ],
      ]),
    );
  }
}
