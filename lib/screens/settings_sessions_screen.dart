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

/// "5 Dec 2026 - 9 Apr 2027", or "Dates not set" when either date is missing.
String _range(String? a, String? b) {
  if (_parse(a) == null || _parse(b) == null) return 'Dates not set';
  return '${_nice(a)} \u2013 ${_nice(b)}';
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
  return '${_nice(_fmt(a))} \u2013 ${_nice(_fmt(b))}';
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
    final cs = Theme.of(context).colorScheme;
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
        isEmpty: false,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(Icons.event_outlined, color: cs.primary),
          suffixIcon: Icon(Icons.calendar_today_outlined, color: cs.primary),
        ),
        child: Text(
          value == null ? 'Choose a date' : _nice(_fmt(value!)),
          style: TextStyle(
            fontSize: 16,
            color: value == null ? cs.onSurfaceVariant : cs.onSurface,
          ),
        ),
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
      );
}

/// Curved school-colour header with a back tile, title and one-line purpose.
Widget _ssHeader(BuildContext context, String title, String subtitle) {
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
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              if (subtitle.isNotEmpty)
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
        ]),
      ),
    ),
  );
}

/// Handle, close button and icon-tile title shared by both form sheets.
Widget _ssSheetTop(BuildContext context, IconData icon, String title, String? subtitle) {
  final cs = Theme.of(context).colorScheme;
  final t = Theme.of(context).textTheme;
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: cs.outlineVariant,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    ),
    const SizedBox(height: 4),
    IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      alignment: Alignment.centerLeft,
      onPressed: () => Navigator.pop(context),
      icon: const Icon(Icons.close),
    ),
    const SizedBox(height: 4),
    Row(children: [
      Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(icon, color: cs.primary, size: 26),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          if (subtitle != null && subtitle.isNotEmpty)
            Text(subtitle, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        ]),
      ),
    ]),
  ]);
}

/// A menu row: icon and text, red when destructive.
PopupMenuItem<String> _ssMenuItem(String value, IconData icon, String text, ColorScheme cs, {bool danger = false}) {
  final c = danger ? cs.error : cs.primary;
  return PopupMenuItem<String>(
    value: value,
    child: Row(children: [
      Icon(icon, size: 20, color: c),
      const SizedBox(width: 12),
      Text(text, style: TextStyle(fontWeight: FontWeight.w600, color: danger ? cs.error : cs.onSurface)),
    ]),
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

  Future<bool> _confirm(String title, String text, String action,
      {IconData icon = Icons.play_arrow_rounded, bool danger = false}) async {
    final cs = Theme.of(context).colorScheme;
    final tone = danger ? cs.error : cs.primary;
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(icon, color: tone, size: 28),
            ),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(text, style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: danger ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError) : null,
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(action),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
    return r == true;
  }

  Future<void> _newSession() async {
    final r = await showAppSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SessionForm(periodType: _type, label: _label),
    );
    if (r != null) await _post('academics/session', r);
  }

  Future<void> _termForm(Map<String, dynamic> session, [Map<String, dynamic>? term]) async {
    final r = await showAppSheet<Map<String, String>>(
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
        '${item['name']} will be deleted. This works only when nothing has been recorded under it.', 'Delete',
        icon: Icons.delete_outline, danger: true);
    if (!ok) return;
    await _post('academics/delete', {'kind': kind, 'id': item['id']});
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: _loading || _error != null
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _newSession,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              icon: const Icon(Icons.add),
              label: const Text('New session', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
      body: Column(children: [
        _ssHeader(context, 'Session and Term', 'Manage academic sessions and their terms'),
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        ErrorBox(_error!),
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _load, child: const Text('Try again')),
                      ],
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _sessions.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                Padding(
                                  padding: EdgeInsets.all(40),
                                  child: Center(child: Text('No sessions yet. Tap New session to create one.')),
                                )
                              ],
                            )
                          : ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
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
    final lower = _label.toLowerCase();
    final menuShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.calendar_month_outlined, color: cs.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s['name'].toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 18)),
              Text(_sessionRange(s),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ]),
          ),
          if (active) ...[const SizedBox(width: 8), _Badge('Active', Colors.green.shade600)],
          PopupMenuButton<String>(
            enabled: !_busy,
            shape: menuShape,
            color: cs.surface,
            onSelected: (v) {
              if (v == 'active') _makeActive(s);
              if (v == 'add') _termForm(s);
              if (v == 'delete') _delete('session', s);
            },
            itemBuilder: (_) => [
              if (!active) _ssMenuItem('active', Icons.play_arrow_outlined, 'Make active', cs),
              _ssMenuItem('add', Icons.add, 'Add $lower', cs),
              if (!active) _ssMenuItem('delete', Icons.delete_outline, 'Delete session', cs, danger: true),
            ],
          ),
        ]),
        const SizedBox(height: 6),
        Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
        if (terms.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 10, 10),
            child: Text('No ${lower}s yet.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ),
        for (int i = 0; i < terms.length; i++) ...[
          if (i > 0) Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.4)),
          _termRow(s, terms[i], t, cs, menuShape),
        ],
      ]),
    );
  }

  Widget _termRow(Map<String, dynamic> s, Map<String, dynamic> term, TextTheme t, ColorScheme cs, ShapeBorder menuShape) {
    final lower = _label.toLowerCase();
    final current = term['is_current'] == true;
    final done = term['status'] == 'completed';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.calendar_today_outlined, size: 17, color: cs.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(term['name'].toString(),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Text(_range(term['start_date']?.toString(), term['end_date']?.toString()),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ),
        if (current) ...[
          _Badge('Active', Colors.green.shade600),
          const SizedBox(width: 6),
        ],
        _Badge(done ? 'Completed' : 'Open', done ? Colors.blue.shade600 : Colors.orange.shade700),
        PopupMenuButton<String>(
          enabled: !_busy,
          shape: menuShape,
          color: cs.surface,
          onSelected: (v) {
            if (v == 'active') _makeActive(s, term);
            if (v == 'edit') _termForm(s, term);
            if (v == 'delete') _delete('term', term);
          },
          itemBuilder: (_) => [
            if (!current) _ssMenuItem('active', Icons.play_arrow_outlined, 'Make active $lower', cs),
            _ssMenuItem('edit', Icons.edit_outlined, 'Edit', cs),
            if (!current) _ssMenuItem('delete', Icons.delete_outline, 'Delete', cs, danger: true),
          ],
        ),
      ]),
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
        return 'Create a new academic session. The 12 Hijri months will be created automatically.';
      case 'Month':
        return 'Create a new academic session. One period per month will be created automatically.';
      default:
        return 'Create a new academic session. First, Second and Third Term will be created automatically.';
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
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ssSheetTop(context, Icons.edit_calendar_outlined, 'New session', null),
          const SizedBox(height: 12),
          Text(_hint, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: 'Session name',
              hintText: '2026/2027',
              prefixIcon: Icon(Icons.edit_calendar_outlined, color: cs.primary),
            ),
          ),
          const SizedBox(height: 12),
          _DateField(label: 'Start date', value: _start, onChanged: (d) => setState(() => _start = d)),
          const SizedBox(height: 12),
          _DateField(label: 'End date', value: _end, onChanged: (d) => setState(() => _end = d)),
          if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: const Text('Create session'),
          ),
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
    final cs = Theme.of(context).colorScheme;
    final edit = widget.term != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ssSheetTop(
            context,
            edit ? Icons.edit_outlined : Icons.add,
            '${edit ? 'Edit' : 'Add'} ${widget.label.toLowerCase()}',
            'Session: ${widget.session['name']}',
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: '${widget.label} name',
              prefixIcon: Icon(Icons.layers_outlined, color: cs.primary),
            ),
          ),
          const SizedBox(height: 12),
          _DateField(label: 'Start date', value: _start, onChanged: (d) => setState(() => _start = d)),
          const SizedBox(height: 12),
          _DateField(label: 'End date', value: _end, onChanged: (d) => setState(() => _end = d)),
          const SizedBox(height: 12),
          PickCard<String>(
            label: 'Status',
            icon: Icons.flag_outlined,
            value: _status,
            items: const [
              DropdownMenuItem(value: 'active', child: Text('Open')),
              DropdownMenuItem(value: 'completed', child: Text('Completed')),
            ],
            onChanged: (v) => setState(() => _status = v ?? _status),
          ),
          if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(edit ? 'Save changes' : 'Add'),
          ),
        ]),
      ),
    );
  }
}
