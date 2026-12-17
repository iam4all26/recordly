import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

Widget _bsHeader(BuildContext context, String title, String subtitle, {Widget? trailing, VoidCallback? onBack, IconData back = Icons.arrow_back}) {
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
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
              child: SizedBox(width: 44, height: 44, child: Icon(back, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          if (trailing != null) trailing,
        ]),
      ),
    ),
  );
}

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
  bool _loading = true, _making = false;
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

  Future<void> _generate() async {
    setState(() => _making = true);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'blank-sheets/pdf', query: _query()) as Map);
      final saved = await saveDownload(
        dialogTitle: 'Save blank sheet',
        fileName: '${d['filename']}',
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'Could not make the PDF. Check your connection.';
    }
    if (!mounted) return;
    setState(() => _making = false);
    if (err != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Widget _pill(ColorScheme cs, String value, IconData icon, String label) {
    final on = _type == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => setState(() => _type = value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: on ? cs.primary : cs.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 16, color: on ? cs.onPrimary : cs.onSurface),
            const SizedBox(width: 4),
            Flexible(
              child: Text(label,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? cs.onPrimary : cs.onSurface)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _switchRow(ColorScheme cs, IconData icon, String title, String? sub, bool v, ValueChanged<bool> on, {bool last = false}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)))),
      child: Row(children: [
        Icon(icon, color: cs.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (sub != null) Text(sub, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ]),
        ),
        Switch(value: v, onChanged: on),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final termsOfSession = _terms.where((x) => _i(x['session_id']) == _sessionId).toList();
    final switches = <Widget>[
      _switchRow(cs, Icons.event_outlined, 'Print the term and session', 'Off leaves them blank to write in', _usePeriod, (v) => setState(() => _usePeriod = v)),
      _switchRow(cs, Icons.edit_note, 'Leave class name blank', 'Prints a line to write the class on', _blankClass, (v) => setState(() => _blankClass = v)),
      if (_type == 'report') ...[
        _switchRow(cs, Icons.star_outline, 'Character traits and skills', null, _traits, (v) => setState(() => _traits = v)),
        _switchRow(cs, Icons.workspace_premium_outlined, 'Position line', null, _position, (v) => setState(() => _position = v), last: true),
      ] else
        _switchRow(cs, Icons.people_outline, 'List the class students', 'Off prints empty rows', _withStudents, (v) => setState(() => _withStudents = v), last: true),
    ];
    return Scaffold(
      body: Column(children: [
        _bsHeader(
          context,
          'Blank sheets',
          'Print empty templates for manual use.',
          trailing: Container(
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
            child: PdfButton(color: Colors.white, path: 'blank-sheets/pdf', dialogTitle: 'Save blank sheet', enabled: true, query: _query),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : SwipeTabs(index: const ['report', 'broadsheet', 'scoresheet'].indexOf(_type), count: 3, onChanged: (i) => setState(() => _type = const ['report', 'broadsheet', 'scoresheet'][i]), child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                  if (_error != null) ErrorBox(_error!),
                  Row(children: [
                    _pill(cs, 'report', Icons.description_outlined, 'Report'),
                    const SizedBox(width: 8),
                    _pill(cs, 'broadsheet', Icons.grid_on, 'Broadsheet'),
                    const SizedBox(width: 8),
                    _pill(cs, 'scoresheet', Icons.assignment_outlined, 'Score sheet'),
                  ]),
                  const SizedBox(height: 14),
                  PickCard<int?>(
                    label: 'Class',
                    icon: Icons.groups_outlined,
                    value: _classId,
                    hint: 'Select class (optional)',
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('No class (empty rows)')),
                      for (final c in _classes) DropdownMenuItem<int?>(value: _i(c['id']), child: Text('${c['name']}')),
                    ],
                    onChanged: (v) {
                      _classId = v;
                      _picked.clear();
                      _subjectId = null;
                      _load();
                    },
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(children: switches),
                  ),
                  if (_usePeriod) ...[
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: PickCard<int>(
                          label: 'Session',
                          icon: Icons.event_note_outlined,
                          value: _sessionId,
                          items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
                          onChanged: (v) => setState(() {
                            _sessionId = v;
                            _termId = null;
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PickCard<int>(
                          label: 'Term',
                          icon: Icons.calendar_view_week_outlined,
                          value: termsOfSession.any((x) => _i(x['id']) == _termId) ? _termId : null,
                          items: [for (final x in termsOfSession) DropdownMenuItem(value: _i(x['id']), child: Text('${x['name']}'))],
                          onChanged: (v) => setState(() => _termId = v),
                        ),
                      ),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  if (_type == 'scoresheet')
                    PickCard<int?>(
                      label: 'Subject (optional)',
                      icon: Icons.menu_book_outlined,
                      value: _subjectId,
                      hint: 'Any subject',
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('Any subject')),
                        for (final s in _subjects) DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}')),
                      ],
                      onChanged: (v) => setState(() => _subjectId = v),
                    )
                  else if (_classId != null && _subjects.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: Text('Subjects (none picked prints empty rows)', style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final s in _subjects)
                        InkWell(
                          borderRadius: BorderRadius.circular(22),
                          onTap: () => setState(() => _picked.contains(_i(s['id'])) ? _picked.remove(_i(s['id'])) : _picked.add(_i(s['id']))),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: _picked.contains(_i(s['id'])) ? cs.primary : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Text('${s['name']}',
                                style: TextStyle(fontWeight: FontWeight.w700, color: _picked.contains(_i(s['id'])) ? cs.onPrimary : cs.onSurface)),
                          ),
                        ),
                    ]),
                  ],
                  if (_type == 'broadsheet') ...[
                    const SizedBox(height: 14),
                    Padding(padding: const EdgeInsets.only(left: 4, bottom: 8), child: Text('Subject columns', style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700))),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'none', label: Text('Total')),
                        ButtonSegment(value: 'ca_exam', label: Text('CA, Exam')),
                        ButtonSegment(value: 'ca_exam_total', label: Text('CA, Exam, Total')),
                      ],
                      selected: {_split},
                      onSelectionChanged: (v) => setState(() => _split = v.first),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(children: [
                      const Expanded(child: Text('Extra empty rows', style: TextStyle(fontWeight: FontWeight.w700))),
                      IconButton(onPressed: _extra > 0 ? () => setState(() => _extra--) : null, icon: const Icon(Icons.remove_circle_outline)),
                      SizedBox(width: 28, child: Center(child: Text('$_extra', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)))),
                      IconButton(onPressed: _extra < 30 ? () => setState(() => _extra++) : null, icon: const Icon(Icons.add_circle_outline)),
                    ]),
                  ),
                  const SizedBox(height: 6),
                  Text(_classId == null ? 'No class picked: sheets print with empty rows and a blank class line.' : 'Pick the options above, then generate the PDF.',
                      style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _making ? null : _generate,
                    icon: _making
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.print_outlined),
                    label: const Text('Generate blank sheets (PDF)'),
                  ),
                ])),
        ),
      ]),
    );
  }
}
