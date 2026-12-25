import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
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
  final Set<int> _picked = {};
  bool _zipping = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool keepTerm = true}) async {
    setState(() {
      _loading = true;
      _error = null;
      _picked.clear();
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

  Future<void> _zip() async {
    if (_picked.isEmpty) return;
    setState(() => _zipping = true);
    String? msg;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'archived-reports/zip', body: {'ids': _picked.toList()}) as Map);
      final saved = await saveDownload(dialogTitle: 'Save report cards (ZIP)', fileName: '${d['filename']}', allowedExtensions: const ['zip'], bytes: base64Decode('${d['file']}'));
      if (saved == null) {
        msg = 'Not saved.';
      } else if ((d['skipped'] as num?) != null && (d['skipped'] as num) > 0) {
        msg = '${d['added']} report(s) saved. ${d['skipped']} file(s) were missing on the server.';
      }
    } on ApiException catch (e) {
      msg = e.message;
    } catch (_) {
      msg = 'The ZIP could not be saved.';
    }
    if (!mounted) return;
    setState(() => _zipping = false);
    if (msg != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(children: [
        RkHeader('Archived reports', subtitle: 'Saved report cards, open one as a PDF', trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.inventory_2_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            )),
        Expanded(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
          RkCard(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
            ]),
          ),
          if (_error != null) ErrorBox(_error!),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else ...[
            if (_rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No archived reports for these filters.'))),
            if (_rows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Expanded(
                    child: CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(_picked.isEmpty ? 'Select all' : '${_picked.length} selected'),
                      value: _picked.length == _rows.length ? true : (_picked.isEmpty ? false : null),
                      tristate: true,
                      onChanged: (_) => setState(() {
                        if (_picked.length == _rows.length) {
                          _picked.clear();
                        } else {
                          _picked
                            ..clear()
                            ..addAll(_rows.map((r) => (r['id'] as num).toInt()).take(60));
                        }
                      }),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: (_picked.isEmpty || _zipping) ? null : _zip,
                    icon: _zipping ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.folder_zip_outlined, size: 18),
                    label: const Text('Download ZIP'),
                  ),
                ]),
              ),
            for (final r in _rows)
              RkCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: Checkbox(
                    value: _picked.contains((r['id'] as num).toInt()),
                    onChanged: (v) => setState(() => v == true ? (_picked.length < 60 ? _picked.add((r['id'] as num).toInt()) : null) : _picked.remove((r['id'] as num).toInt())),
                  ),
                  title: Text('${r['student_name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(['${r['class_name']}', '${r['term_name']}', '${r['generated_at']}'.split(' ').first].where((e) => e.isNotEmpty).join('  |  ')),
                  trailing: _busyId == r['id'] ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.picture_as_pdf_outlined, size: 20, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 4), Text('Save as PDF', maxLines: 1, softWrap: false, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary))]),
                  onTap: _busyId != null ? null : () => _open(r),
                ),
              ),
            if (_limited) Text('Showing the latest 300. Narrow the filters to see others.', style: t.bodySmall),
            Text('Tick up to 60 report cards, then download them together as one ZIP.', style: t.bodySmall),
          ],
        ]),
      ),
        ),
      ]),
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

  Widget _tile(ColorScheme cs, IconData icon, Color c, String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Icon(icon, color: c, size: 22),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = _r;
    final names = ((r?['unmatched_names'] as List?) ?? const []).map((e) => '$e').toList();
    final willChange = ((r?['will_change'] as num?) ?? 0).toInt();
    final card = BoxDecoration(
      color: cs.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
    );
    return Scaffold(
      body: Column(children: [
        CurvedHeader(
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
                const Expanded(child: Text('Smart Gender Sync', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.auto_awesome, color: Colors.white),
                ),
              ]),
            ),
          ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: card,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
                  child: Icon(Icons.groups_outlined, color: cs.primary, size: 28),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Set Male or Female from each student\'s first name, using the shared Recordly name list. Preview first; nothing changes until you apply.',
                    style: TextStyle(fontSize: 13.5, height: 1.35),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            PickCard<String>(
              value: _mode,
              label: 'Which students',
              icon: Icons.groups_outlined,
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
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(false),
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Preview'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: (_busy || r == null || _applied || willChange <= 0) ? null : () => _run(true),
                  icon: const Icon(Icons.check),
                  label: Text(willChange > 0 && !_applied ? 'Apply ($willChange)' : 'Apply'),
                ),
              ),
            ]),
            if (r != null) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: card,
                child: Column(children: [
                  Row(children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                      child: Icon(_applied ? Icons.task_alt : Icons.find_in_page_outlined, color: cs.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_applied ? 'Done' : 'Preview result', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text('Students checked: ${r['checked']}', style: TextStyle(color: cs.onSurfaceVariant)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    _tile(cs, Icons.male, const Color(0xFF2F6FED), '${r['male']}', 'Matched\nmale'),
                    const SizedBox(width: 8),
                    _tile(cs, Icons.female, const Color(0xFFE0457B), '${r['female']}', 'Matched\nfemale'),
                    const SizedBox(width: 8),
                    _tile(cs, Icons.sync, const Color(0xFF1E9E5A), '${r['will_change']}', _applied ? 'Updated' : 'Will be\nchanged'),
                    const SizedBox(width: 8),
                    _tile(cs, Icons.help_outline, cs.onSurfaceVariant, '${r['unmatched']}', 'Not\nfound'),
                  ]),
                ]),
              ),
              if (names.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFE08A00).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.error, color: Color(0xFFE08A00)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Names not found (set these by hand)', style: TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        for (final n in names) Padding(padding: const EdgeInsets.symmetric(vertical: 1), child: Text(n)),
                        if ((r['unmatched'] as num) > names.length)
                          Text('and ${(r['unmatched'] as num) - names.length} more', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      ]),
                    ),
                  ]),
                ),
              ],
            ],
          ]),
        ),
      ]),
    );
  }
}
