import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

String _fmt(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Old records may hold 0000-00-00 or an empty value: treat any date before the year 2000 as "not set".
DateTime? _parse(String? s) {
  if (s == null || s.isEmpty) return null;
  final d = DateTime.tryParse(s);
  return (d == null || d.year < 2000) ? null : d;
}

/// "5 Dec 2026 to 9 Apr 2027", or "Dates not set" when either date is missing.
String _range(String? a, String? b) {
  if (_parse(a) == null || _parse(b) == null) return 'Dates not set';
  return '${_nice(a)} to ${_nice(b)}';
}

/// A session without its own dates shows the span of its terms instead.
String _sessionRange(Map s) {
  var a = _parse(s['start_date']?.toString());
  var b = _parse(s['end_date']?.toString());
  if (a == null || b == null) {
    for (final t in ((s['terms'] as List?) ?? const [])) {
      final ts = _parse(t['start_date']?.toString());
      final te = _parse(t['end_date']?.toString());
      if (ts != null && (a == null || ts.isBefore(a))) a = ts;
      if (te != null && (b == null || te.isAfter(b))) b = te;
    }
  }
  if (a == null || b == null) return 'Dates not set';
  return '${_nice(_fmt(a))} to ${_nice(_fmt(b))}';
}

String _nice(String? s) {
  final d = _parse(s);
  if (d == null) return 'Not set';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

/// A tappable field that shows a date and opens the date picker.
class _DateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  const _DateField({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        FocusScope.of(context).unfocus();
        final now = DateTime.now();
        final d = await showDatePicker(
          context: context,
          initialDate: value ?? now,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (d != null) onChanged(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined)),
        child: Text(value == null ? 'Choose a date' : _nice(_fmt(value!))),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  const _Badge(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
      );
}

/// Sessions and their periods (terms). Admin only.
class SettingsSessionsScreen extends ConsumerStatefulWidget {
  const SettingsSessionsScreen({super.key});

  @override
  ConsumerState<SettingsSessionsScreen> createState() => _SettingsSessionsScreenState();
}

class _SettingsSessionsScreenState extends ConsumerState<SettingsSessionsScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _sessions = [];
  String _label = 'Term';
  String _type = 'Term';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Map<String, dynamic> _asMap(dynamic v) => Map<String, dynamic>.from(v as Map);

  void _apply(dynamic d) {
    final m = _asMap(d);
    _sessions = ((m['sessions'] as List?) ?? const []).map((e) => _asMap(e)).toList();
    _label = (m['period_label'] ?? 'Term').toString();
    _type = (m['period_type'] ?? 'Term').toString();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'academics/sessions');
      if (!mounted) return;
      setState(() {
        _apply(d);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  /// Sends a change, then shows the fresh list the server returns.
  Future<bool> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', path, body: body);
      if (!mounted) return false;
      setState(() {
        _apply(d);
        _busy = false;
      });
      final msg = _asMap(d)['message'];
      if (msg != null) _snack(msg.toString());
      return true;
    } on ApiException catch (e) {
      if (!mounted) return false;
      setState(() => _busy = false);
      _snack(e.message);
      return false;
    }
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

  Future<void> _newSession() async {
    final r = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SessionForm(periodType: _type, label: _label),
    );
    if (r != null) await _post('academics/session', r);
  }

  Future<void> _termForm(Map<String, dynamic> session, [Map<String, dynamic>? term]) async {
    final r = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TermForm(label: _label, session: session, term: term),
    );
    if (r == null) return;
    await _post('academics/term', {
      if (term != null) 'id': term['id'] else 'session_id': session['id'],
      ...r,
    });
  }

  Future<void> _makeActive(Map<String, dynamic> session, [Map<String, dynamic>? term]) async {
    final what = term == null ? 'session ${session['name']}' : '${term['name']} of ${session['name']}';
    final ok = await _confirm('Change active session', 'Make $what the active one? The whole school will use it straight away.', 'Make active');
    if (!ok) return;
    await _post('academics/current', {
      'session_id': session['id'],
      if (term != null) 'term_id': term['id'],
    });
  }

  Future<void> _delete(String kind, Map<String, dynamic> item) async {
    final ok = await _confirm('Delete ${kind == 'session' ? 'session' : _label.toLowerCase()}?',
        '${item['name']} will be deleted. This works only when nothing has been recorded under it.', 'Delete');
    if (!ok) return;
    await _post('academics/delete', {'kind': kind, 'id': item['id']});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Session and term')),
      floatingActionButton: _loading || _error != null
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _newSession,
              icon: const Icon(Icons.add),
              label: const Text('New session'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    ErrorBox(_error!),
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: _load, child: const Text('Try again')),
                  ]),
                )
              : Column(children: [
                  if (_busy) const LinearProgressIndicator(minHeight: 3),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: _sessions.isEmpty
                          ? ListView(children: const [
                              Padding(
                                padding: EdgeInsets.all(40),
                                child: Center(child: Text('No sessions yet. Tap New session to create one.')),
                              )
                            ])
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                              children: [for (final s in _sessions) _sessionCard(s, t, cs)],
                            ),
                    ),
                  ),
                ]),
    );
  }

  Widget _sessionCard(Map<String, dynamic> s, TextTheme t, ColorScheme cs) {
    final terms = ((s['terms'] as List?) ?? const []).map((e) => _asMap(e)).toList();
    final active = s['is_current'] == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 6, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(s['name'].toString(),
                        style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  if (active) ...[const SizedBox(width: 8), _Badge('Active', Colors.green.shade600)],
                ]),
                Text(_sessionRange(s),
                    style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
            PopupMenuButton<String>(
              enabled: !_busy,
              onSelected: (v) {
                if (v == 'active') _makeActive(s);
                if (v == 'add') _termForm(s);
                if (v == 'delete') _delete('session', s);
              },
              itemBuilder: (_) => [
                if (!active) const PopupMenuItem(value: 'active', child: Text('Make active')),
                PopupMenuItem(value: 'add', child: Text('Add ${_label.toLowerCase()}')),
                if (!active) const PopupMenuItem(value: 'delete', child: Text('Delete session')),
              ],
            ),
          ]),
          const Divider(height: 16),
          if (terms.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10, right: 10),
              child: Text('No ${_label.toLowerCase()}s yet.', style: t.bodySmall),
            ),
          for (final term in terms)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(term['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(_range(term['start_date']?.toString(), term['end_date']?.toString()),
                        style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
                if (term['is_current'] == true) ...[
                  _Badge('Active', Colors.green.shade600),
                  const SizedBox(width: 6),
                ],
                _Badge(term['status'] == 'completed' ? 'Completed' : 'Open',
                    term['status'] == 'completed' ? Colors.blue.shade600 : Colors.orange.shade700),
                PopupMenuButton<String>(
                  enabled: !_busy,
                  onSelected: (v) {
                    if (v == 'active') _makeActive(s, term);
                    if (v == 'edit') _termForm(s, term);
                    if (v == 'delete') _delete('term', term);
                  },
                  itemBuilder: (_) => [
                    if (term['is_current'] != true)
                      PopupMenuItem(value: 'active', child: Text('Make active ${_label.toLowerCase()}')),
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    if (term['is_current'] != true) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _SessionForm extends StatefulWidget {
  final String periodType;
  final String label;
  const _SessionForm({required this.periodType, required this.label});

  @override
  State<_SessionForm> createState() => _SessionFormState();
}

class _SessionFormState extends State<_SessionForm> {
  final _name = TextEditingController();
  DateTime? _start;
  DateTime? _end;
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _hint {
    switch (widget.periodType) {
      case 'Hijri':
        return 'The 12 Hijri months are created automatically.';
      case 'Month':
        return 'One period per month is created automatically.';
      default:
        return 'First, Second and Third Term are created automatically. You can edit them after.';
    }
  }

  void _save() {
    final n = _name.text.trim();
    if (n.isEmpty) return setState(() => _problem = 'Enter the session name, for example 2026/2027.');
    if (_start == null || _end == null) return setState(() => _problem = 'Choose the start and end dates.');
    if (!_start!.isBefore(_end!)) return setState(() => _problem = 'The start date must be before the end date.');
    Navigator.pop(context, {'name': n, 'start_date': _fmt(_start!), 'end_date': _fmt(_end!)});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('New session', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Session name', hintText: '2026/2027'),
          ),
          const SizedBox(height: 12),
          _DateField(label: 'Start date', value: _start, onChanged: (d) => setState(() => _start = d)),
          const SizedBox(height: 12),
          _DateField(label: 'End date', value: _end, onChanged: (d) => setState(() => _end = d)),
          const SizedBox(height: 8),
          Text(_hint, style: t.bodySmall),
          if (_problem != null) ...[const SizedBox(height: 10), ErrorBox(_problem!)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Create session')),
        ]),
      ),
    );
  }
}

class _TermForm extends StatefulWidget {
  final String label;
  final Map<String, dynamic> session;
  final Map<String, dynamic>? term;
  const _TermForm({required this.label, required this.session, this.term});

  @override
  State<_TermForm> createState() => _TermFormState();
}

class _TermFormState extends State<_TermForm> {
  late final TextEditingController _name;
  DateTime? _start;
  DateTime? _end;
  String _status = 'active';
  String? _problem;

  @override
  void initState() {
    super.initState();
    final t = widget.term;
    _name = TextEditingController(text: t?['name']?.toString() ?? '');
    _start = _parse(t?['start_date']?.toString());
    _end = _parse(t?['end_date']?.toString());
    _status = (t?['status'] ?? 'active').toString();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final n = _name.text.trim();
    if (n.isEmpty) return setState(() => _problem = 'Enter the name.');
    if (_start == null || _end == null) return setState(() => _problem = 'Choose the start and end dates.');
    if (_start!.isAfter(_end!)) return setState(() => _problem = 'The start date cannot be after the end date.');
    Navigator.pop(context, {
      'name': n,
      'start_date': _fmt(_start!),
      'end_date': _fmt(_end!),
      'status': _status,
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final edit = widget.term != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${edit ? 'Edit' : 'Add'} ${widget.label.toLowerCase()}',
              style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text('Session ${widget.session['name']}', style: t.bodySmall),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: '${widget.label} name'),
          ),
          const SizedBox(height: 12),
          _DateField(label: 'Start date', value: _start, onChanged: (d) => setState(() => _start = d)),
          const SizedBox(height: 12),
          _DateField(label: 'End date', value: _end, onChanged: (d) => setState(() => _end = d)),
          const SizedBox(height: 12),
          PickField<String>(
            value: _status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: const [
              DropdownMenuItem(value: 'active', child: Text('Open')),
              DropdownMenuItem(value: 'completed', child: Text('Completed')),
            ],
            onChanged: (v) => setState(() => _status = v ?? _status),
          ),
          if (_problem != null) ...[const SizedBox(height: 10), ErrorBox(_problem!)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(edit ? 'Save changes' : 'Add')),
        ]),
      ),
    );
  }
}
