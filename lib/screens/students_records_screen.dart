import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Graduate students, mark students as left, and bring them back. Admin only.
class StudentsRecordsScreen extends ConsumerStatefulWidget {
  /// 0 = Graduate, 1 = Left, 2 = Past students
  final int initialTab;
  const StudentsRecordsScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<StudentsRecordsScreen> createState() => _StudentsRecordsScreenState();
}

class _StudentsRecordsScreenState extends ConsumerState<StudentsRecordsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _booting = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _sessions = [], _classes = [];
  int? _currentSession;

  // Graduate / Left tabs: active students of one class
  int? _classId;
  List<Map<String, dynamic>> _active = [];
  bool _loadingActive = false;
  final Set<int> _picked = {};

  // Past tab
  String _pastType = 'graduated';
  int _pastSession = 0;
  int _pastClass = 0;
  List<Map<String, dynamic>> _past = [];
  bool _loadingPast = false;
  bool _pastLimited = false;
  final Set<int> _pastPicked = {};

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this, initialIndex: widget.initialTab.clamp(0, 2))
      ..addListener(() {
        if (!_tabs.indexIsChanging) setState(() {});
      });
    _boot();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Map<String, dynamic> _asMap(dynamic v) => Map<String, dynamic>.from(v as Map);
  List<Map<String, dynamic>> _maps(dynamic v) => ((v as List?) ?? const []).map((e) => _asMap(e)).toList();

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _boot() async {
    try {
      final d = _asMap(await ref.read(appProvider.notifier).cachedGet('students/options'));
      _sessions = _maps(d['sessions']);
      _classes = _maps(d['classes']);
      _currentSession = (d['current_session_id'] as num?)?.toInt();
      if (_classes.isNotEmpty) _classId = (_classes.first['id'] as num).toInt();
      _pastSession = _currentSession ?? 0;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (!mounted) return;
    setState(() => _booting = false);
    if (_error == null) {
      _loadActive();
      _loadPast();
    }
  }

  Future<void> _loadActive() async {
    if (_classId == null) return;
    setState(() {
      _loadingActive = true;
      _picked.clear();
    });
    try {
      final d = _asMap(await ref.read(appProvider.notifier).authed('GET', 'students/list', query: {
        if (_currentSession != null) 'session_id': _currentSession,
        'class_id': _classId,
      }));
      _active = _maps(d['students']).where((s) => (s['status'] ?? 'active') == 'active').toList();
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _loadingActive = false);
  }

  Future<void> _loadPast() async {
    setState(() {
      _loadingPast = true;
      _pastPicked.clear();
    });
    try {
      final d = _asMap(await ref.read(appProvider.notifier).authed('GET', 'students/past', query: {
        'type': _pastType,
        if (_pastSession > 0) 'session_id': _pastSession,
        if (_pastClass > 0) 'class_id': _pastClass,
      }));
      _past = _maps(d['students']);
      _pastLimited = d['limited'] == true;
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _loadingPast = false);
  }

  String get _className {
    for (final c in _classes) {
      if ((c['id'] as num).toInt() == _classId) return c['name'].toString();
    }
    return '';
  }

  Future<bool> _confirm(String title, String text, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return r == true;
  }

  Future<Map<String, dynamic>?> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final d = _asMap(await ref.read(appProvider.notifier).authed('POST', path, body: body));
      if (!mounted) return null;
      setState(() => _busy = false);
      return d;
    } on ApiException catch (e) {
      if (!mounted) return null;
      setState(() => _busy = false);
      _snack(e.message);
      return null;
    }
  }

  Future<void> _graduate() async {
    final n = _picked.length;
    final ok = await _confirm('Graduate students?',
        '$n student(s) from $_className will be marked as graduated. Their records are sealed in their final term. You can re-admit them later.',
        'Graduate');
    if (!ok) return;
    final d = await _post('students/graduate', {'ids': _picked.toList()});
    if (d == null) return;
    final skipped = ((d['skipped'] as List?) ?? const []).map((e) => e.toString()).toList();
    _snack(d['message']?.toString() ?? 'Done.');
    if (skipped.isNotEmpty && mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Some were skipped'),
          content: Text(skipped.join('\n')),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
    }
    _loadActive();
    _loadPast();
  }

  Future<void> _leave() async {
    final r = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _LeaveForm(count: _picked.length, className: _className),
    );
    if (r == null) return;
    final d = await _post('students/leave', {'ids': _picked.toList(), ...r});
    if (d == null) return;
    _snack(d['message']?.toString() ?? 'Done.');
    _loadActive();
    _loadPast();
  }

  Future<void> _readmit() async {
    final r = await showModalBottomSheet<Map<String, int>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReadmitForm(
        count: _pastPicked.length,
        classes: _classes,
        sessions: _sessions,
        initialSession: _currentSession,
      ),
    );
    if (r == null) return;
    final d = await _post('students/readmit', {'type': _pastType, 'ids': _pastPicked.toList(), ...r});
    if (d == null) return;
    _snack(d['message']?.toString() ?? 'Done.');
    _loadPast();
    _loadActive();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Graduate and exit'),
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Graduate'), Tab(text: 'Left'), Tab(text: 'Past students')]),
      ),
      body: _booting
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
              : Column(children: [
                  if (_busy) const LinearProgressIndicator(minHeight: 3),
                  Expanded(
                    child: TabBarView(controller: _tabs, children: [
                      _activeTab(graduate: true),
                      _activeTab(graduate: false),
                      _pastTab(),
                    ]),
                  ),
                ]),
    );
  }

  Widget _activeTab({required bool graduate}) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final all = _active.isNotEmpty && _picked.length == _active.length;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: PickField<int>(
          value: _classId,
          decoration: const InputDecoration(labelText: 'Class'),
          items: [
            for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text(c['name'].toString()))
          ],
          onChanged: (v) {
            setState(() => _classId = v);
            _loadActive();
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
        child: Text(
          graduate
              ? 'Graduated students leave the active registers. Their results and fees stay as they were.'
              : 'Use this for transfers and withdrawals. Students leave the active registers straight away.',
          style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
      ),
      if (_active.isNotEmpty)
        CheckboxListTile(
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text('Select all (${_active.length})'),
          value: all,
          onChanged: (v) => setState(() {
            _picked.clear();
            if (v == true) _picked.addAll(_active.map((s) => (s['id'] as num).toInt()));
          }),
        ),
      Expanded(
        child: _loadingActive
            ? const Center(child: CircularProgressIndicator())
            : _active.isEmpty
                ? const Center(child: Text('No active students in this class.'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    itemCount: _active.length,
                    itemBuilder: (_, i) {
                      final s = _active[i];
                      final id = (s['id'] as num).toInt();
                      return Card(
                        child: CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(s['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text((s['reg_number'] ?? '').toString()),
                          value: _picked.contains(id),
                          onChanged: (v) => setState(() => v == true ? _picked.add(id) : _picked.remove(id)),
                        ),
                      );
                    },
                  ),
      ),
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: (_busy || _picked.isEmpty) ? null : (graduate ? _graduate : _leave),
              icon: Icon(graduate ? Icons.school : Icons.logout),
              label: Text(graduate
                  ? 'Graduate ${_picked.length} student${_picked.length == 1 ? '' : 's'}'
                  : 'Mark ${_picked.length} as left'),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _pastTab() {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final all = _past.isNotEmpty && _pastPicked.length == _past.length;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'graduated', label: Text('Graduated')),
            ButtonSegment(value: 'left', label: Text('Left')),
          ],
          selected: {_pastType},
          onSelectionChanged: (v) {
            setState(() => _pastType = v.first);
            _loadPast();
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Row(children: [
          Expanded(
            child: PickField<int>(
              value: _pastSession,
              decoration: InputDecoration(labelText: _pastType == 'graduated' ? 'Graduated in' : 'Left in'),
              items: [
                const DropdownMenuItem(value: 0, child: Text('Any session')),
                for (final s in _sessions) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text(s['name'].toString()))
              ],
              onChanged: (v) {
                setState(() => _pastSession = v ?? 0);
                _loadPast();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PickField<int>(
              value: _pastClass,
              decoration: const InputDecoration(labelText: 'Class'),
              items: [
                const DropdownMenuItem(value: 0, child: Text('Any class')),
                for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text(c['name'].toString()))
              ],
              onChanged: (v) {
                setState(() => _pastClass = v ?? 0);
                _loadPast();
              },
            ),
          ),
        ]),
      ),
      if (_past.isNotEmpty)
        CheckboxListTile(
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text('Select all (${_past.length})${_pastLimited ? ' - first 300 shown' : ''}'),
          value: all,
          onChanged: (v) => setState(() {
            _pastPicked.clear();
            if (v == true) _pastPicked.addAll(_past.map((s) => (s['id'] as num).toInt()));
          }),
        ),
      Expanded(
        child: _loadingPast
            ? const Center(child: CircularProgressIndicator())
            : _past.isEmpty
                ? const Center(child: Text('No students found.'))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    itemCount: _past.length,
                    itemBuilder: (_, i) {
                      final s = _past[i];
                      final id = (s['id'] as num).toInt();
                      final extra = [
                        s['class_name'],
                        s['session_name'],
                        if ((s['date_left'] ?? '').toString().isNotEmpty) s['date_left'],
                      ].where((e) => e != null && e.toString().isNotEmpty).join(' - ');
                      final reason = (s['reason'] ?? '').toString();
                      return Card(
                        child: CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(s['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            [(s['reg_number'] ?? '').toString(), extra, if (reason.isNotEmpty) 'Reason: $reason']
                                .where((e) => e.isNotEmpty)
                                .join('\n'),
                            style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                          value: _pastPicked.contains(id),
                          onChanged: (v) => setState(() => v == true ? _pastPicked.add(id) : _pastPicked.remove(id)),
                        ),
                      );
                    },
                  ),
      ),
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: (_busy || _pastPicked.isEmpty) ? null : _readmit,
              icon: const Icon(Icons.undo),
              label: Text('Re-admit ${_pastPicked.length} student${_pastPicked.length == 1 ? '' : 's'}'),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _LeaveForm extends StatefulWidget {
  final int count;
  final String className;
  const _LeaveForm({required this.count, required this.className});

  @override
  State<_LeaveForm> createState() => _LeaveFormState();
}

class _LeaveFormState extends State<_LeaveForm> {
  final _reason = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Mark as left', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text('${widget.count} student(s) from ${widget.className}', style: t.bodySmall),
          const SizedBox(height: 14),
          TextField(
            controller: _reason,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Reason (optional)', hintText: 'Transferred, withdrawn, relocated...'),
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime.now(),
              );
              if (d != null) setState(() => _date = d);
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Date left', suffixIcon: Icon(Icons.calendar_today_outlined)),
              child: Text(_iso(_date)),
            ),
          ),
          const SizedBox(height: 8),
          Text('They leave the active registers now. The current session and term are recorded.', style: t.bodySmall),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, {'reason': _reason.text.trim(), 'date_left': _iso(_date)}),
            child: const Text('Mark as left'),
          ),
        ]),
      ),
    );
  }
}

class _ReadmitForm extends StatefulWidget {
  final int count;
  final List<Map<String, dynamic>> classes;
  final List<Map<String, dynamic>> sessions;
  final int? initialSession;
  const _ReadmitForm({required this.count, required this.classes, required this.sessions, this.initialSession});

  @override
  State<_ReadmitForm> createState() => _ReadmitFormState();
}

class _ReadmitFormState extends State<_ReadmitForm> {
  int? _class;
  int? _session;

  @override
  void initState() {
    super.initState();
    _session = widget.initialSession ?? (widget.sessions.isEmpty ? null : (widget.sessions.first['id'] as num).toInt());
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Re-admit students', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text('${widget.count} student(s)', style: t.bodySmall),
          const SizedBox(height: 14),
          PickField<int>(
            value: _class,
            decoration: const InputDecoration(labelText: 'Place in class'),
            items: [
              for (final c in widget.classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text(c['name'].toString()))
            ],
            onChanged: (v) => setState(() => _class = v),
          ),
          const SizedBox(height: 12),
          PickField<int>(
            value: _session,
            decoration: const InputDecoration(labelText: 'For session'),
            items: [
              for (final s in widget.sessions) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text(s['name'].toString()))
            ],
            onChanged: (v) => setState(() => _session = v),
          ),
          const SizedBox(height: 8),
          Text('Their old graduation or exit record stays in their history.', style: t.bodySmall),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: (_class == null || _session == null)
                ? null
                : () => Navigator.pop(context, {'class_id': _class!, 'session_id': _session!}),
            child: const Text('Re-admit'),
          ),
        ]),
      ),
    );
  }
}
