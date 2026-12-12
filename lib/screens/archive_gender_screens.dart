import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Saved report card PDFs, one per student and term (the website's Archived Reports page).
class ArchivedReportsScreen extends ConsumerStatefulWidget {
  const ArchivedReportsScreen({super.key});

  @override
  ConsumerState<ArchivedReportsScreen> createState() => _ArchivedReportsScreenState();
}

class _ArchivedReportsScreenState extends ConsumerState<ArchivedReportsScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _classes = [], _rows = [];
  int? _sessionId, _termId, _classId;
  String _q = '';
  bool _loading = true, _limited = false;
  int? _busyId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool keepTerm = true}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'archived-reports', query: {
        if (_sessionId != null) 'session_id': _sessionId,
        'term_id': keepTerm ? (_termId ?? 0) : 0,
        if (_classId != null) 'class_id': _classId,
        if (_q.trim().isNotEmpty) 'q': _q.trim(),
      }) as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _classes = _maps(d['classes']);
      _sessionId = (d['session_id'] as num?)?.toInt();
      _termId = (d['term_id'] as num?)?.toInt();
      _rows = _maps(d['reports']);
      _limited = d['limited'] == true;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open(Map<String, dynamic> r) async {
    final id = (r['id'] as num).toInt();
    setState(() => _busyId = id);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'archived-reports/pdf', query: {'id': id}) as Map);
      final saved = await saveDownload(dialogTitle: 'Save report card', fileName: '${d['filename']}', allowedExtensions: const ['pdf'], bytes: base64Decode('${d['pdf']}'));
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The PDF could not be saved.';
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    if (err != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Archived reports')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
          Text('Report cards that were saved earlier. Open one to save it as a PDF.', style: t.bodyMedium),
          const SizedBox(height: 12),
          PickField<int?>(
            value: _sessionId,
            decoration: const InputDecoration(labelText: 'Session'),
            items: [for (final s in _sessions) DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
            onChanged: (v) {
              _sessionId = v;
              _termId = null;
              _load(keepTerm: false);
            },
          ),
          const SizedBox(height: 12),
          PickField<int?>(
            value: _termId,
            decoration: const InputDecoration(labelText: 'Term (all if empty)'),
            onClear: () {
              _termId = null;
              _load(keepTerm: false);
            },
            items: [for (final s in _terms) DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
            onChanged: (v) {
              _termId = v;
              _load();
            },
          ),
          const SizedBox(height: 12),
          PickField<int?>(
            value: _classId,
            decoration: const InputDecoration(labelText: 'Class (all if empty)'),
            onClear: () {
              _classId = null;
              _load();
            },
            items: [for (final s in _classes) DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
            onChanged: (v) {
              _classId = v;
              _load();
            },
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: InputDecoration(labelText: 'Student name', prefixIcon: const Icon(Icons.search), suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _load)),
            textInputAction: TextInputAction.search,
            onChanged: (v) => _q = v,
            onSubmitted: (_) => _load(),
          ),
          const SizedBox(height: 14),
          if (_error != null) ErrorBox(_error!),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else ...[
            if (_rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No archived reports for these filters.'))),
            for (final r in _rows)
              Card(
                child: ListTile(
                  title: Text('${r['student_name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(['${r['class_name']}', '${r['term_name']}', '${r['generated_at']}'.split(' ').first].where((e) => e.isNotEmpty).join('  |  ')),
                  trailing: _busyId == r['id'] ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.picture_as_pdf),
                  onTap: _busyId != null ? null : () => _open(r),
                ),
              ),
            if (_limited) Text('Showing the latest 300. Narrow the filters to see others.', style: t.bodySmall),
          ],
        ]),
      ),
    );
  }
}

/// Fills in student gender from the shared first-name dictionary (the website's Smart Gender Sync).
class GenderSyncScreen extends ConsumerStatefulWidget {
  const GenderSyncScreen({super.key});

  @override
  ConsumerState<GenderSyncScreen> createState() => _GenderSyncScreenState();
}

class _GenderSyncScreenState extends ConsumerState<GenderSyncScreen> {
  String _mode = 'missing_only';
  Map<String, dynamic>? _r;
  bool _busy = false, _applied = false;
  String? _error;

  Future<void> _run(bool apply) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _r = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'students/gender-sync', body: {'mode': _mode, 'apply': apply}) as Map);
      _applied = apply;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not finish. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = _r;
    final names = ((r?['unmatched_names'] as List?) ?? const []).map((e) => '$e').toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Smart gender sync')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Sets Male or Female from each student\'s first name, using the shared Recordly name list. Preview first; nothing changes until you apply.', style: t.bodyMedium),
        const SizedBox(height: 14),
        PickField<String>(
          value: _mode,
          decoration: const InputDecoration(labelText: 'Which students'),
          items: const [
            DropdownMenuItem(value: 'missing_only', child: Text('Only students with no gender yet')),
            DropdownMenuItem(value: 'all', child: Text('All students (overwrites existing gender)')),
          ],
          onChanged: (v) => setState(() {
            _mode = v ?? 'missing_only';
            _r = null;
          }),
        ),
        const SizedBox(height: 14),
        if (_error != null) ErrorBox(_error!),
        FilledButton(onPressed: _busy ? null : () => _run(false), child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Preview')),
        if (r != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_applied ? 'Done' : 'Preview', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('Students checked: ${r['checked']}'),
                Text('Matched as male: ${r['male']}'),
                Text('Matched as female: ${r['female']}'),
                Text(_applied ? 'Updated: ${r['will_change']}' : 'Will be changed: ${r['will_change']}'),
                Text('Not found in the list: ${r['unmatched']}'),
              ]),
            ),
          ),
          if (!_applied && (r['will_change'] as num) > 0) ...[
            const SizedBox(height: 12),
            FilledButton(onPressed: _busy ? null : () => _run(true), child: Text('Apply to ${r['will_change']} students')),
          ],
          if (names.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Names not found (set these by hand)', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            for (final n in names) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(n)),
            if ((r['unmatched'] as num) > names.length) Text('and ${(r['unmatched'] as num) - names.length} more', style: t.bodySmall),
          ],
        ],
      ]),
    );
  }
}
