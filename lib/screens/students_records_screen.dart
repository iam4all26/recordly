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
  late bool _showPast = widget.initialTab == 2; // Past students is its own view, opened from the history icon
  late final bool _pastOnly = widget.initialTab == 2; // opened straight from the hub: back leaves the screen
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
    _tabs = TabController(length: 2, vsync: this, initialIndex: widget.initialTab.clamp(0, 1))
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
    final r = await showAppSheet<Map<String, String>>(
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
    final r = await showAppSheet<Map<String, int>>(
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

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  Widget _header(BuildContext context) {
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
                onTap: () => (_showPast && !_pastOnly) ? setState(() => _showPast = false) : Navigator.of(context).maybePop(),
                child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_showPast ? 'Past students' : 'Graduate & Exit', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text(_showPast ? 'Graduated and left students. Re-admit them here.' : 'Move students out of active register', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            if (!_showPast)
              Tooltip(
                message: 'Past students',
                child: Material(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _showPast = true),
                    child: const SizedBox(width: 46, height: 46, child: Icon(Icons.history, color: Colors.white)),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _pillTabs(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const labels = ['Graduate', 'Left'];
    const icons = [Icons.school_outlined, Icons.logout];
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
      child: Row(children: [
        for (var i = 0; i < 2; i++)
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _tabs.animateTo(i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(color: _tabs.index == i ? cs.primary : Colors.transparent, borderRadius: BorderRadius.circular(14)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icons[i], size: 17, color: _tabs.index == i ? cs.onPrimary : cs.onSurfaceVariant),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _tabs.index == i ? cs.onPrimary : cs.onSurface)),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _info(BuildContext context, String text) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline, color: cs.primary, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
      ]),
    );
  }

  Widget _selectAll(BuildContext context, String label, bool all, int picked, ValueChanged<bool?> onChanged) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        Checkbox(value: all, onChanged: onChanged),
        Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800))),
        Text('$picked selected', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700, fontSize: 13)),
      ]),
    );
  }

  Widget _tile(BuildContext context, {required Map<String, dynamic> s, required bool on, required ValueChanged<bool?> onChanged, String? extra}) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: on ? cs.primary.withValues(alpha: 0.6) : cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => onChanged(!on),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
          child: Row(children: [
            Checkbox(value: on, onChanged: onChanged),
            CircleAvatar(
              radius: 21,
              backgroundColor: cs.primary.withValues(alpha: 0.12),
              child: Text(_ini(s['name'].toString()), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 14)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if ((s['reg_number'] ?? '').toString().isNotEmpty) Text(s['reg_number'].toString(), style: Theme.of(context).textTheme.bodySmall),
                if (extra != null && extra.isNotEmpty) Text(extra, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !(_showPast && !_pastOnly),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _showPast = false);
      },
      child: Scaffold(
      body: Column(children: [
        _header(context),
        if (_booting)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_error != null)
          Expanded(child: Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)))
        else if (_showPast) ...[
          if (_busy) const LinearProgressIndicator(minHeight: 3),
          Expanded(child: _pastTab()),
        ] else ...[
          _pillTabs(context),
          if (_busy) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: TabBarView(controller: _tabs, children: [
              _activeTab(graduate: true),
              _activeTab(graduate: false),
            ]),
          ),
        ],
      ]),
      ),
    );
  }

  Widget _bottomButton(String label, IconData icon, VoidCallback? onTap) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(onPressed: onTap, icon: Icon(icon), label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ),
      ),
    );
  }

  Widget _activeTab({required bool graduate}) {
    final all = _active.isNotEmpty && _picked.length == _active.length;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), children: [
          PickCard<int>(
            label: 'Class',
            icon: Icons.layers_outlined,
            value: _classId,
            items: [for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text(c['name'].toString()))],
            onChanged: (v) {
              setState(() => _classId = v);
              _loadActive();
            },
          ),
          const SizedBox(height: 10),
          _info(
              context,
              graduate
                  ? 'Graduated students leave the active registers. Their results and fees stay as they were.'
                  : 'Use this for transfers and withdrawals. Students leave the active registers straight away.'),
          if (_active.isNotEmpty)
            _selectAll(context, 'Select all (${_active.length})', all, _picked.length, (v) {
              setState(() {
                _picked.clear();
                if (v == true) _picked.addAll(_active.map((s) => (s['id'] as num).toInt()));
              });
            }),
          if (_loadingActive) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loadingActive && _active.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No active students in this class.'))),
          if (!_loadingActive)
            for (final s in _active)
              _tile(
                context,
                s: s,
                on: _picked.contains((s['id'] as num).toInt()),
                onChanged: (v) => setState(() => v == true ? _picked.add((s['id'] as num).toInt()) : _picked.remove((s['id'] as num).toInt())),
              ),
        ]),
      ),
      _bottomButton(
        graduate ? 'Graduate ${_picked.length} student${_picked.length == 1 ? '' : 's'}' : 'Mark ${_picked.length} as Left',
        graduate ? Icons.school_outlined : Icons.logout,
        (_busy || _picked.isEmpty) ? null : (graduate ? _graduate : _leave),
      ),
    ]);
  }

  Widget _pastTab() {
    final cs = Theme.of(context).colorScheme;
    final all = _past.isNotEmpty && _pastPicked.length == _past.length;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              for (final e in const [('graduated', 'Graduated'), ('left', 'Left')])
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() => _pastType = e.$1);
                      _loadPast();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: _pastType == e.$1 ? cs.primary : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                      child: Text(e.$2, style: TextStyle(fontWeight: FontWeight.w800, color: _pastType == e.$1 ? cs.onPrimary : cs.onSurface)),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: PickCard<int>(
                label: _pastType == 'graduated' ? 'Graduated in' : 'Left in',
                icon: Icons.calendar_month_outlined,
                value: _pastSession,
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
              child: PickCard<int>(
                label: 'Class',
                icon: Icons.layers_outlined,
                value: _pastClass,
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
          const SizedBox(height: 10),
          if (_past.isNotEmpty)
            _selectAll(context, 'Select all (${_past.length})${_pastLimited ? ' - first 300 shown' : ''}', all, _pastPicked.length, (v) {
              setState(() {
                _pastPicked.clear();
                if (v == true) _pastPicked.addAll(_past.map((s) => (s['id'] as num).toInt()));
              });
            }),
          if (_loadingPast) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loadingPast && _past.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No students found.'))),
          if (!_loadingPast)
            for (final s in _past)
              _tile(
                context,
                s: s,
                on: _pastPicked.contains((s['id'] as num).toInt()),
                onChanged: (v) => setState(() => v == true ? _pastPicked.add((s['id'] as num).toInt()) : _pastPicked.remove((s['id'] as num).toInt())),
                extra: [
                  [s['class_name'], s['session_name'], if ((s['date_left'] ?? '').toString().isNotEmpty) s['date_left']].where((e) => e != null && e.toString().isNotEmpty).join(' - '),
                  if ((s['reason'] ?? '').toString().isNotEmpty) 'Reason: ${s['reason']}',
                ].where((e) => e.toString().isNotEmpty).join('\n'),
              ),
        ]),
      ),
      _bottomButton('Re-admit ${_pastPicked.length} student${_pastPicked.length == 1 ? '' : 's'}', Icons.undo, (_busy || _pastPicked.isEmpty) ? null : _readmit),
    ]);
  }
}

Widget _recHead(BuildContext context, IconData icon, String title, String subtitle) {
  final cs = Theme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(children: [
      ColorTile(icon, color: cs.primary, size: 46),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    ]),
  );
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
          _recHead(context, Icons.logout, 'Mark as Left', '${widget.count} student(s) from ${widget.className}'),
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
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, {'reason': _reason.text.trim(), 'date_left': _iso(_date)}),
            icon: const Icon(Icons.logout),
            label: const Text('Mark as left'),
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
          _recHead(context, Icons.undo, 'Re-admit Students', '${widget.count} student(s)'),
          PickCard<int>(
            value: _class,
            label: 'Place in class',
            icon: Icons.layers_outlined,
            items: [
              for (final c in widget.classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text(c['name'].toString()))
            ],
            onChanged: (v) => setState(() => _class = v),
          ),
          const SizedBox(height: 12),
          PickCard<int>(
            value: _session,
            label: 'For session',
            icon: Icons.calendar_month_outlined,
            items: [
              for (final s in widget.sessions) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text(s['name'].toString()))
            ],
            onChanged: (v) => setState(() => _session = v),
          ),
          const SizedBox(height: 8),
          Text('Their old graduation or exit record stays in their history.', style: t.bodySmall),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: (_class == null || _session == null)
                ? null
                : () => Navigator.pop(context, {'class_id': _class!, 'session_id': _session!}),
            icon: const Icon(Icons.check),
            label: const Text('Re-admit'),
          ),
        ]),
      ),
    );
  }
}
