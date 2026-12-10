import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

/// Blank report sheet, blank broadsheet and blank subject score sheet, saved as PDF.
class BlankSheetsScreen extends ConsumerStatefulWidget {
  const BlankSheetsScreen({super.key});

  @override
  ConsumerState<BlankSheetsScreen> createState() => _BlankSheetsScreenState();
}

class _BlankSheetsScreenState extends ConsumerState<BlankSheetsScreen> {
  String _type = 'report';
  String _split = 'none';
  List<Map<String, dynamic>> _classes = [], _sessions = [], _terms = [], _subjects = [];
  int? _classId, _sessionId, _termId, _subjectId;
  final Set<int> _picked = {};
  bool _traits = true, _position = true, _blankClass = false, _withStudents = true, _usePeriod = false;
  int _extra = 0;
  bool _loading = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'blank-sheets/options', query: {if (_classId != null) 'class_id': _classId}) as Map);
      _classes = _maps(d['classes']);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _subjects = _maps(d['subjects']);
      final cur = Map<String, dynamic>.from((d['current'] as Map?) ?? const {});
      _sessionId ??= cur['session_id'] == null || _i(cur['session_id']) == 0 ? null : _i(cur['session_id']);
      _termId ??= cur['term_id'] == null || _i(cur['term_id']) == 0 ? null : _i(cur['term_id']);
      if (_classId != null && !_classes.any((c) => _i(c['id']) == _classId)) _classId = null;
      if (_subjectId != null && !_subjects.any((s) => _i(s['id']) == _subjectId)) _subjectId = null;
      _picked.removeWhere((id) => !_subjects.any((s) => _i(s['id']) == id));
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Map<String, dynamic> _query() => {
        'type': _type,
        if (_classId != null) 'class_id': _classId,
        if (_usePeriod && _sessionId != null) 'session_id': _sessionId,
        if (_usePeriod && _termId != null) 'term_id': _termId,
        if (_type != 'scoresheet' && _picked.isNotEmpty) 'subject_ids': _picked.join(','),
        if (_type == 'scoresheet' && _subjectId != null) 'subject_id': _subjectId,
        'include_traits': _traits ? 1 : 0,
        'show_position': _position ? 1 : 0,
        'blank_class': _blankClass ? 1 : 0,
        'with_students': _withStudents ? 1 : 0,
        if (_type == 'broadsheet') 'split': _split,
        'extra_rows': _extra,
      };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final termsOfSession = _terms.where((x) => _i(x['session_id']) == _sessionId).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Blank sheets'), actions: [
        PdfButton(
          path: 'blank-sheets/pdf',
          dialogTitle: 'Save blank sheet',
          enabled: true,
          query: _query,
        ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'report', label: Text('Report')),
                  ButtonSegment(value: 'broadsheet', label: Text('Broadsheet')),
                  ButtonSegment(value: 'scoresheet', label: Text('Score sheet')),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 14),
              PickField<int>(
                value: _classId,
                decoration: const InputDecoration(labelText: 'Class (optional)'),
                onClear: () {
                  _classId = null;
                  _picked.clear();
                  _subjectId = null;
                  _load();
                },
                items: [for (final c in _classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
                onChanged: (v) {
                  _classId = v;
                  _picked.clear();
                  _subjectId = null;
                  _load();
                },
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Print the term and session'),
                subtitle: const Text('Off leaves them blank to write in'),
                value: _usePeriod,
                onChanged: (v) => setState(() => _usePeriod = v),
              ),
              if (_usePeriod) ...[
                PickField<int>(
                  value: _sessionId,
                  decoration: const InputDecoration(labelText: 'Session'),
                  items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
                  onChanged: (v) => setState(() {
                    _sessionId = v;
                    _termId = null;
                  }),
                ),
                const SizedBox(height: 10),
                PickField<int>(
                  value: termsOfSession.any((x) => _i(x['id']) == _termId) ? _termId : null,
                  decoration: const InputDecoration(labelText: 'Term'),
                  items: [for (final x in termsOfSession) DropdownMenuItem(value: _i(x['id']), child: Text('${x['name']}'))],
                  onChanged: (v) => setState(() => _termId = v),
                ),
                const SizedBox(height: 10),
              ],
              if (_type == 'scoresheet')
                PickField<int>(
                  value: _subjectId,
                  decoration: const InputDecoration(labelText: 'Subject (optional)'),
                  onClear: () => setState(() => _subjectId = null),
                  items: [for (final s in _subjects) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
                  onChanged: (v) => setState(() => _subjectId = v),
                )
              else if (_classId != null && _subjects.isNotEmpty) ...[
                Text('Subjects (none picked prints empty rows)', style: t.labelLarge),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 0, children: [
                  for (final s in _subjects)
                    FilterChip(
                      label: Text('${s['name']}'),
                      selected: _picked.contains(_i(s['id'])),
                      onSelected: (v) => setState(() => v ? _picked.add(_i(s['id'])) : _picked.remove(_i(s['id']))),
                    ),
                ]),
              ],
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Leave class name blank'), subtitle: const Text('Prints a line to write the class on'), value: _blankClass, onChanged: (v) => setState(() => _blankClass = v)),
              if (_type == 'report') ...[
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Character traits and skills'), value: _traits, onChanged: (v) => setState(() => _traits = v)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Position line'), value: _position, onChanged: (v) => setState(() => _position = v)),
              ] else
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('List the class students'),
                  subtitle: const Text('Off prints empty rows'),
                  value: _withStudents,
                  onChanged: (v) => setState(() => _withStudents = v),
                ),
              if (_type == 'broadsheet') ...[
                const SizedBox(height: 4),
                Text('Subject columns', style: t.labelLarge),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'none', label: Text('Total')),
                    ButtonSegment(value: 'ca_exam', label: Text('CA, Exam')),
                    ButtonSegment(value: 'ca_exam_total', label: Text('CA, Exam, Total')),
                  ],
                  selected: {_split},
                  onSelectionChanged: (v) => setState(() => _split = v.first),
                ),
                const SizedBox(height: 8),
              ],
              Row(children: [
                Expanded(child: Text('Extra empty rows: $_extra')),
                IconButton(onPressed: _extra > 0 ? () => setState(() => _extra--) : null, icon: const Icon(Icons.remove_circle_outline)),
                IconButton(onPressed: _extra < 30 ? () => setState(() => _extra++) : null, icon: const Icon(Icons.add_circle_outline)),
              ]),
              const SizedBox(height: 8),
              Text(_classId == null ? 'No class picked: sheets print with empty rows and a blank class line.' : 'Tap the PDF button at the top to save the sheet.', style: t.bodySmall),
            ]),
    );
  }
}
