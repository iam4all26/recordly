import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

class _Row {
  final int id;
  final String name;
  final TextEditingController ca1;
  final TextEditingController ca2;
  final TextEditingController exam;
  _Row(this.id, this.name, int? a, int? b, int? c)
      : ca1 = TextEditingController(text: a?.toString() ?? ''),
        ca2 = TextEditingController(text: b?.toString() ?? ''),
        exam = TextEditingController(text: c?.toString() ?? '');

  void dispose() {
    ca1.dispose();
    ca2.dispose();
    exam.dispose();
  }
}

class ScoresScreen extends ConsumerStatefulWidget {
  const ScoresScreen({super.key});

  @override
  ConsumerState<ScoresScreen> createState() => _ScoresScreenState();
}

class _ScoresScreenState extends ConsumerState<ScoresScreen> {
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _subjects = [];
  int? _classId;
  int? _subjectId;
  List<_Row> _rows = [];
  int _maxCa1 = 20, _maxCa2 = 20, _maxExam = 60;
  bool _usesCa2 = true;
  bool _loadingClasses = true;
  bool _loading = false;
  bool _saving = false;
  bool _dirty = false;
  String? _error;
  String? _info;
  // The session and term the scores belong to. A teacher works in the current term and only sees it;
  // an administrator may pick any session and term (for example to go back to an earlier one).
  List<Map<String, dynamic>> _periods = [];
  bool _canChoose = false;
  int? _sessionId, _termId;
  String? _sessionName, _termName;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _clearRows() {
    for (final r in _rows) {
      r.dispose();
    }
    _rows = [];
    _dirty = false;
  }

  Future<void> _loadClasses() async {
    setState(() {
      _loadingClasses = true;
      _error = null;
    });
    try {
      final d = await _ctrl.cachedGet('staff/classes', query: {'feature': 'scores'});
      _classes = ((d as Map)['classes'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (_classes.isNotEmpty) _classId = _classes.first['id'] as int;
      _loadingClasses = false;
      if (mounted) setState(() {});
      if (_classId != null) await _loadSubjects();
    } on ApiException catch (e) {
      if (mounted) setState(() {
        _loadingClasses = false;
        _error = e.message;
      });
    }
  }

  Future<void> _loadSubjects() async {
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
      _subjects = [];
      _subjectId = null;
      _clearRows();
    });
    try {
      final d = await _ctrl.cachedGet('scores/options', query: {'class_id': _classId, ..._periodQuery()});
      final m = Map<String, dynamic>.from(d as Map);
      _canChoose = m['can_choose_period'] == true;
      _periods = ((m['periods'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final per = m['period'] is Map ? Map<String, dynamic>.from(m['period'] as Map) : <String, dynamic>{};
      _sessionId = (per['session_id'] as num?)?.toInt() ?? _sessionId;
      _termId = (per['term_id'] as num?)?.toInt() ?? _termId;
      _sessionName = per['session']?.toString();
      _termName = per['term']?.toString();
      _subjects = ((m['subjects'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _applyLimits(m['limits']);
      if (_subjects.isEmpty) {
        _info = 'No subjects have a teacher assigned for this class this term. Ask the administrator to assign teachers.';
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Only an administrator sends a session and term; for a teacher the server uses the current ones.
  Map<String, dynamic> _periodQuery() =>
      (_canChoose && _sessionId != null && _termId != null) ? {'session_id': _sessionId, 'term_id': _termId} : {};

  List<Map<String, dynamic>> get _termsOfSession {
    for (final x in _periods) {
      if (x['id'] == _sessionId) {
        return ((x['terms'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    }
    return [];
  }

  void _applyLimits(dynamic l) {
    if (l is! Map) return;
    _maxCa1 = (l['max_ca1'] as num?)?.toInt() ?? _maxCa1;
    _maxCa2 = (l['max_ca2'] as num?)?.toInt() ?? _maxCa2;
    _maxExam = (l['max_exam'] as num?)?.toInt() ?? _maxExam;
    _usesCa2 = l['uses_ca2'] == true;
  }

  Future<void> _loadSheet() async {
    if (_classId == null || _subjectId == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _clearRows();
    });
    try {
      final d = await _ctrl.cachedGet('scores/sheet',
          query: {'class_id': _classId, 'subject_id': _subjectId, ..._periodQuery()});
      final m = Map<String, dynamic>.from(d as Map);
      _applyLimits(m['limits']);
      _rows = ((m['students'] as List?) ?? const []).map((e) {
        final r = Map<String, dynamic>.from(e as Map);
        return _Row(r['id'] as int, r['name'].toString(), (r['ca1'] as num?)?.toInt(),
            (r['ca2'] as num?)?.toInt(), (r['exam'] as num?)?.toInt());
      }).toList();
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('You have scores that are not saved.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep editing')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Discard')),
        ],
      ),
    );
    return r == true;
  }

  int? _val(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : int.tryParse(t);
  }

  /// Returns an error text, or null when every box is valid.
  String? _validate() {
    for (final r in _rows) {
      final checks = <List<Object>>[
        [r.ca1, _maxCa1, _usesCa2 ? '1st CA' : 'Test'],
        if (_usesCa2) [r.ca2, _maxCa2, '2nd CA'],
        [r.exam, _maxExam, 'Exam'],
      ];
      for (final c in checks) {
        final ctrl = c[0] as TextEditingController;
        final t = ctrl.text.trim();
        if (t.isEmpty) continue;
        final n = int.tryParse(t);
        if (n == null || n < 0 || n > (c[1] as int)) {
          return '${r.name}: ${c[2]} must be a whole number from 0 to ${c[1]}.';
        }
      }
    }
    return null;
  }

  Future<void> _save() async {
    final err = _validate();
    if (err != null) {
      _snack(err);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final queued = await _ctrl.sendQueued('scores/save',
          label: 'Scores ${_classes.firstWhere((c) => c['id'] == _classId, orElse: () => {'name': ''})['name']}, ${_subjects.firstWhere((s) => s['id'] == _subjectId, orElse: () => {'name': ''})['name']}',
          dedupeKey: 'scores:$_classId:$_subjectId:${_termId ?? 0}',
          body: {
        'class_id': _classId,
        'subject_id': _subjectId,
        ..._periodQuery(),
        'scores': [
          for (final r in _rows)
            {
              'student_id': r.id,
              'ca1': _val(r.ca1),
              'ca2': _usesCa2 ? _val(r.ca2) : null,
              'exam': _val(r.exam),
            }
        ],
      });
      _dirty = false;
      _snack(queued
          ? 'No connection. Scores are saved on this phone and will upload by itself.'
          : 'Scores saved.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Widget _field(TextEditingController c, String label, int max) {
    return Expanded(
      child: TextField(
        controller: c,
        enabled: !_saving,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.next,
        textAlign: TextAlign.center,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
        onChanged: (_) => setState(() => _dirty = true),
        decoration: InputDecoration(
          labelText: '$label ($max)',
          floatingLabelBehavior: FloatingLabelBehavior.always,
          isDense: true,
        ),
      ),
    );
  }

  /// Session or term: a drop-down for an administrator, a plain read-only box for a teacher.
  Widget _periodBox({required String label, required IconData icon, required String? text, Widget? picker}) {
    if (picker != null) return picker;
    final cs = Theme.of(context).colorScheme;
    return InputDecorator(
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), filled: true, fillColor: cs.primary.withValues(alpha: 0.06)),
      child: Text(text ?? '-', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }

  Future<void> _changePeriod({int? sessionId, int? termId}) async {
    if (_saving) return;
    if (!await _confirmDiscard()) return;
    setState(() {
      if (sessionId != null && sessionId != _sessionId) {
        _sessionId = sessionId;
        final ts = _termsOfSession;
        final cur = ts.where((t) => t['is_current'] == true).toList();
        _termId = cur.isNotEmpty ? cur.first['id'] as int : (ts.isNotEmpty ? ts.first['id'] as int : null);
      }
      if (termId != null) _termId = termId;
    });
    await _loadSubjects();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final maxTotal = _maxCa1 + (_usesCa2 ? _maxCa2 : 0) + _maxExam;
    Widget shadow(Widget child) => Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.12), blurRadius: 14, offset: const Offset(0, 5))],
          ),
          child: child,
        );
    Widget chip(IconData icon, String text) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: cs.primary),
              const SizedBox(width: 6),
              Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 13))),
            ]),
          ),
        );
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        body: Column(children: [
          CurvedHeader(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 30),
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
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Enter scores', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                      Text('Record students\' assessment scores', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                    ]),
                  ),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.fact_check_outlined, color: Colors.white),
                  ),
                ]),
              ),
            ),
          ),
          Expanded(
            child: _loadingClasses
                ? const Center(child: CircularProgressIndicator())
                : _classes.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: _error != null
                            ? ErrorBox(_error!)
                            : const Text('You are not assigned to any class. Please contact the school administrator.'),
                      )
                    : Column(children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: Column(children: [
                            Row(children: [
                              Expanded(
                                child: _periodBox(
                                  label: 'Session',
                                  icon: Icons.event_note_outlined,
                                  text: _sessionName,
                                  picker: (_canChoose && _periods.isNotEmpty)
                                      ? shadow(PickField<int>(
                                          value: _sessionId,
                                          isExpanded: true,
                                          decoration: const InputDecoration(labelText: 'Session', prefixIcon: Icon(Icons.event_note_outlined)),
                                          items: [
                                            for (final x in _periods)
                                              DropdownMenuItem(value: x['id'] as int, child: Text(x['name'].toString())),
                                          ],
                                          onChanged: _saving ? null : (v) => v == null ? null : _changePeriod(sessionId: v),
                                        ))
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _periodBox(
                                  label: 'Term',
                                  icon: Icons.layers_outlined,
                                  text: _termName,
                                  picker: (_canChoose && _periods.isNotEmpty)
                                      ? shadow(PickField<int>(
                                          value: _termId,
                                          isExpanded: true,
                                          decoration: const InputDecoration(labelText: 'Term', prefixIcon: Icon(Icons.layers_outlined)),
                                          items: [
                                            for (final x in _termsOfSession)
                                              DropdownMenuItem(value: x['id'] as int, child: Text(x['name'].toString())),
                                          ],
                                          onChanged: _saving ? null : (v) => v == null ? null : _changePeriod(termId: v),
                                        ))
                                      : null,
                                ),
                              ),
                            ]),
                            const SizedBox(height: 10),
                            shadow(PickField<int>(
                              value: _classId,
                              decoration: const InputDecoration(labelText: 'Class', prefixIcon: Icon(Icons.groups_outlined)),
                              items: [
                                for (final c in _classes)
                                  DropdownMenuItem(value: c['id'] as int, child: Text(c['name'].toString())),
                              ],
                              onChanged: _saving
                                  ? null
                                  : (v) async {
                                      if (v == null || v == _classId) return;
                                      if (!await _confirmDiscard()) return;
                                      setState(() => _classId = v);
                                      await _loadSubjects();
                                    },
                            )),
                            const SizedBox(height: 10),
                            shadow(PickField<int>(
                              value: _subjectId,
                              decoration: const InputDecoration(labelText: 'Subject', prefixIcon: Icon(Icons.menu_book_outlined)),
                              items: [
                                for (final s in _subjects)
                                  DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString())),
                              ],
                              onChanged: (_saving || _subjects.isEmpty)
                                  ? null
                                  : (v) async {
                                      if (v == null || v == _subjectId) return;
                                      if (!await _confirmDiscard()) return;
                                      setState(() => _subjectId = v);
                                      await _loadSheet();
                                    },
                            )),
                          ]),
                        ),
                        if (_error != null) Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)),
                        if (_info != null) Padding(padding: const EdgeInsets.all(16), child: Text(_info!)),
                        if (_rows.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                            child: Card(
                              margin: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Icon(Icons.assignment_outlined, color: cs.primary),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text('Assessment components', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: cs.primary))),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                                      child: Text('Total: $maxTotal', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
                                    ),
                                  ]),
                                  const SizedBox(height: 10),
                                  Row(children: [
                                    chip(Icons.checklist, '${_usesCa2 ? '1st CA' : 'Test'} ($_maxCa1)'),
                                    if (_usesCa2) ...[const SizedBox(width: 8), chip(Icons.checklist, '2nd CA ($_maxCa2)')],
                                    const SizedBox(width: 8),
                                    chip(Icons.description_outlined, 'Exam ($_maxExam)'),
                                  ]),
                                ]),
                              ),
                            ),
                          ),
                        Expanded(
                          child: _loading
                              ? const Center(child: CircularProgressIndicator())
                              : _subjectId == null
                                  ? const SizedBox.shrink()
                                  : _rows.isEmpty
                                      ? const Center(child: Text('No students in this class.'))
                                      : ListView.separated(
                                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                                          itemCount: _rows.length,
                                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                                          itemBuilder: (_, i) {
                                            final r = _rows[i];
                                            final total = (_val(r.ca1) ?? 0) + (_usesCa2 ? (_val(r.ca2) ?? 0) : 0) + (_val(r.exam) ?? 0);
                                            return Card(
                                              margin: EdgeInsets.zero,
                                              child: Padding(
                                                padding: const EdgeInsets.all(12),
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Row(children: [
                                                      PersonAvatar(name: r.name, radius: 21),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: Text('${i + 1}. ${r.name}',
                                                            maxLines: 2,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5)),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                        decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                                                        child: Text('Total: $total / $maxTotal',
                                                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: cs.primary)),
                                                      ),
                                                    ]),
                                                    const SizedBox(height: 12),
                                                    Row(children: [
                                                      _field(r.ca1, _usesCa2 ? '1st CA' : 'Test', _maxCa1),
                                                      if (_usesCa2) ...[
                                                        const SizedBox(width: 8),
                                                        _field(r.ca2, '2nd CA', _maxCa2),
                                                      ],
                                                      const SizedBox(width: 8),
                                                      _field(r.exam, 'Exam', _maxExam),
                                                    ]),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                        ),
                        if (_rows.isNotEmpty)
                          SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).cardTheme.color,
                                  borderRadius: BorderRadius.circular(26),
                                  border: Border.all(color: cs.primary.withValues(alpha: 0.12)),
                                  boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.2), blurRadius: 22, offset: const Offset(0, 8))],
                                ),
                                child: FilledButton(
                                  onPressed: _saving ? null : _save,
                                  child: _saving
                                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                                      : const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                          Icon(Icons.check, size: 22),
                                          SizedBox(width: 8),
                                          Text('Save scores'),
                                        ]),
                                ),
                              ),
                            ),
                          ),
                      ]),
          ),
        ]),
      ),
    );
  }
}
