import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

/// Academic transcripts: find a student by name or reg number (or list a class) and save the transcript as a PDF.
class TranscriptsScreen extends ConsumerStatefulWidget {
  const TranscriptsScreen({super.key});

  @override
  ConsumerState<TranscriptsScreen> createState() => _TranscriptsScreenState();
}

class _TranscriptsScreenState extends ConsumerState<TranscriptsScreen> {
  final _q = TextEditingController();
  List<Map<String, dynamic>> _classes = [], _students = [];
  int? _classId;
  bool _loading = true, _searched = false;
  int? _busyId;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'transcripts', query: {
        if (_classId != null) 'class_id': _classId,
        if (_classId == null && _q.text.trim().isNotEmpty) 'q': _q.text.trim(),
      }) as Map);
      _classes = _maps(d['classes']);
      _students = _maps(d['students']);
      _searched = _classId != null || _q.text.trim().isNotEmpty;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _make(Map<String, dynamic> s) async {
    final id = (s['id'] as num).toInt();
    setState(() => _busyId = id);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'transcripts/pdf', body: {'student_id': id}) as Map);
      final saved = await saveDownload(
        dialogTitle: 'Save transcript',
        fileName: '${d['filename']}',
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The transcript could not be saved.';
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    if (err != null) _say(err);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        RkHeader('Transcripts', subtitle: 'Search a student and save the PDF', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.school_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
        if (_loading || _busyId != null) const LinearProgressIndicator(minHeight: 3),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(children: [
            TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) {
                _classId = null;
                _load();
              },
              decoration: InputDecoration(
                labelText: 'Search by name or reg number',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () {
                    _classId = null;
                    _load();
                  },
                ),
              ),
            ),
            PickField<int>(
              value: _classId ?? 0,
              decoration: const InputDecoration(labelText: 'Or list a class'),
              items: [
                const DropdownMenuItem(value: 0, child: Text('No class chosen')),
                for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}')),
              ],
              onChanged: (v) {
                _classId = (v == null || v == 0) ? null : v;
                if (_classId != null) _q.clear();
                _load();
              },
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            if (_error != null) ErrorBox(_error!),
            if (!_loading && _error == null && !_searched)
              const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: Text('Search for a student or choose a class.')))
            else if (!_loading && _error == null && _students.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: Text('No students found.'))),
            for (final s in _students)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: RkCard(
                  margin: EdgeInsets.zero,
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      if (('${s['reg_number']}').isNotEmpty) '${s['reg_number']}',
                      if (('${s['class']}').isNotEmpty) '${s['class']}',
                      if (('${s['status']}').isNotEmpty && s['status'] != 'active') '${s['status']}',
                    ].join('  |  ')),
                    trailing: _busyId == (s['id'] as num).toInt()
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.picture_as_pdf_outlined, size: 20, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 4), Text('Save as PDF', maxLines: 1, softWrap: false, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary))]),
                    onTap: _busyId != null ? null : () => _make(s),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}
