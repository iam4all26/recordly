import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'widgets.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _parse(String? s) {
  if (s == null || s.isEmpty) return null;
  final d = DateTime.tryParse(s);
  return (d == null || d.year < 2000) ? null : d;
}

String _nice(String? s) {
  final d = _parse(s);
  return d == null ? 'Not set' : '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// The school calendar (term dates and holidays on a month view) and the holidays list. Admin only.
class SettingsCalendarScreen extends ConsumerStatefulWidget {
  const SettingsCalendarScreen({super.key});

  @override
  ConsumerState<SettingsCalendarScreen> createState() => _SettingsCalendarScreenState();
}

class _SettingsCalendarScreenState extends ConsumerState<SettingsCalendarScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  List<Map<String, dynamic>> _sessions = [], _terms = [], _holidays = [];
  int? _sessionId, _termId;
  bool _termDatesSet = true;
  List<Map<String, dynamic>> _weeks = [];

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this)..addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  List<Map<String, dynamic>> get _termsOfSession => _terms.where((t) => t['session_id'] == _sessionId).toList();

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _loadHolidays();
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadHolidays() async {
    final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'academics/holidays',
        query: {if (_sessionId != null) 'session_id': _sessionId, if (_termId != null) 'term_id': _termId}) as Map);
    _sessions = _maps(d['sessions']);
    _terms = _maps(d['terms']);
    _sessionId = (d['session_id'] as num?)?.toInt();
    _termId = (d['term_id'] as num?)?.toInt();
    _termDatesSet = d['term_dates_set'] == true;
    _holidays = _maps(d['holidays']);
    await _loadWeeks();
  }

  /// The weeks of the chosen term with their activities (the website's "weekly activities").
  Future<void> _loadWeeks() async {
    try {
      final w = Map<String, dynamic>.from(await _ctrl.authed('GET', 'academics/weekly-activities',
          query: {if (_sessionId != null) 'session_id': _sessionId, if (_termId != null) 'term_id': _termId}) as Map);
      _weeks = _maps(w['weeks']);
    } catch (_) {
      _weeks = [];
    }
  }

  Future<void> _editWeek(Map<String, dynamic> w) async {
    final c = TextEditingController(text: '${w['activity'] ?? ''}');
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Week ${w['week']} activity'),
        content: TextField(controller: c, maxLines: 5, maxLength: 2000, decoration: const InputDecoration(hintText: 'What is happening this week?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (text == null || _termId == null) return;
    await _post('academics/weekly-activities', {'term_id': _termId, 'week': w['week'], 'activity': text});
  }

  Widget _weeksTab() {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      _pickers(),
      const SizedBox(height: 12),
      if (_weeks.isEmpty)
        const ErrorBox('No weeks to show. Set the term start and end dates in Session and term first.')
      else
        for (final w in _weeks)
          Card(
            shape: w['current'] == true ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: cs.primary, width: 1.6)) : null,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text('Week ${w['week']}${w['current'] == true ? '  (this week)' : ''}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  IconButton(
                    tooltip: 'Edit activity',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: _busy ? null : () => _editWeek(w),
                  ),
                ]),
                Text('${_nice('${w['start']}')} to ${_nice('${w['end']}')}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 8),
                if ('${w['activity']}'.isNotEmpty) Text('${w['activity']}') else Text('No activity set for this week.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                if ((w['holidays'] as List?)?.isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final h in (w['holidays'] as List))
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(Icons.beach_access, size: 16, color: Colors.orange.shade800),
                        label: Text('$h', style: const TextStyle(fontSize: 12)),
                      ),
                  ]),
                ],
              ]),
            ),
          ),
    ]);
  }

  /// Holidays that cover a day (a holiday group has a start and an end date).
  List<Map<String, dynamic>> _holidaysOn(DateTime d) {
    final out = <Map<String, dynamic>>[];
    for (final h in _holidays) {
      final a = _parse(h['start_date']?.toString());
      final b = _parse(h['end_date']?.toString());
      if (a == null || b == null) continue;
      final day = DateTime(d.year, d.month, d.day);
      if (!day.isBefore(DateTime(a.year, a.month, a.day)) && !day.isAfter(DateTime(b.year, b.month, b.day))) out.add(h);
    }
    return out;
  }

  void _showHoliday(DateTime d) {
    final list = _holidaysOn(d);
    if (list.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final t = Theme.of(ctx).textTheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final h in list) ...[
                Row(children: [
                  Icon(Icons.beach_access, color: Colors.orange.shade800),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${h['name']}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                ]),
                const SizedBox(height: 6),
                Text(h['start_date'] == h['end_date'] ? _nice('${h['start_date']}') : '${_nice('${h['start_date']}')} to ${_nice('${h['end_date']}')}'),
                if (h['start_date'] != h['end_date'])
                  Text('${(_parse('${h['end_date']}')!.difference(_parse('${h['start_date']}')!).inDays + 1)} days', style: t.bodySmall),
                const SizedBox(height: 4),
                Text('Attendance cannot be taken on a holiday.', style: t.bodySmall),
                const SizedBox(height: 12),
              ],
              Row(children: [
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _holidayForm(list.first);
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
              ]),
            ]),
          ),
        );
      },
    );
  }

  Future<void> _reloadHolidays() async {
    setState(() => _busy = true);
    try {
      await _loadHolidays();
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Sends a change, shows the server's message and reloads both lists.
  Future<void> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      _snack((d['message'] ?? 'Saved.').toString());
      await _loadHolidays();
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _holidayForm([Map<String, dynamic>? h]) async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HolidayForm(holiday: h),
    );
    if (r == null) return;
    await _post('academics/holidays', {
      'action': h == null ? 'add' : 'edit',
      if (h != null) 'ids': h['ids'],
      ...r,
    });
  }

  Future<void> _deleteHoliday(Map<String, dynamic> h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete holiday?'),
        content: Text('${h['name']} (${h['days']} day${h['days'] == 1 ? '' : 's'}) will be removed. Attendance can be taken on those days again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await _post('academics/holidays', {'action': 'delete', 'ids': h['ids']});
  }

  Widget _holidaysTab() {
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      _pickers(),
      const SizedBox(height: 16),
      if (!_termDatesSet)
        const ErrorBox('This term has no start and end dates yet. Set them in Session and term first, then holidays for the term will show here.')
      else if (_holidays.isEmpty)
        const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No holidays in this term.')))
      else
        for (final h in _holidays)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: ListTile(
                leading: AccentIcon(Icons.beach_access, color: Colors.orange.shade700),
                title: Text(h['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(h['start_date'] == h['end_date']
                    ? _nice(h['start_date'].toString())
                    : '${_nice(h['start_date'].toString())} to ${_nice(h['end_date'].toString())}  (${h['days']} days)'),
                trailing: PopupMenuButton<String>(
                  enabled: !_busy,
                  onSelected: (v) => v == 'edit' ? _holidayForm(h) : _deleteHoliday(h),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
            ),
          ),
      if (_termDatesSet) Text('Attendance cannot be taken on a holiday.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
    ]);
  }

  Widget _pickers() {
    return Column(children: [
      PickField<int>(
        value: _sessionId,
        decoration: const InputDecoration(labelText: 'Session'),
        items: [for (final s in _sessions) DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))],
        onChanged: _busy
            ? null
            : (v) {
                if (v == null) return;
                setState(() {
                  _sessionId = v;
                  _termId = null;
                });
                _reloadHolidays();
              },
      ),
      const SizedBox(height: 12),
      PickField<int>(
        value: _termsOfSession.any((t) => t['id'] == _termId) ? _termId : null,
        decoration: const InputDecoration(labelText: 'Term'),
        items: [for (final t in _termsOfSession) DropdownMenuItem(value: t['id'] as int, child: Text(t['name'].toString()))],
        onChanged: _busy
            ? null
            : (v) {
                if (v == null) return;
                setState(() => _termId = v);
                _reloadHolidays();
              },
      ),
    ]);
  }

  /// The school year as a calendar: term dates, holidays and school days for the chosen term.
  Widget _calendarTab() {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    Map<String, dynamic>? term;
    for (final x in _terms) {
      if (x['id'] == _termId) term = x;
    }
    final start = _parse(term?['start_date']?.toString());
    final end = _parse(term?['end_date']?.toString());
    final children = <Widget>[_pickers(), const SizedBox(height: 16)];
    if (term == null || !_termDatesSet || start == null || end == null || end.isBefore(start)) {
      children.add(const ErrorBox('This term has no start and end dates yet. Set them in Session and term first, then the calendar will show here.'));
      return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: children);
    }
    DateTime d0(DateTime d) => DateTime(d.year, d.month, d.day);
    final holidayDays = <DateTime>{};
    for (final h in _holidays) {
      final a = _parse(h['start_date']?.toString());
      final b = _parse(h['end_date']?.toString());
      if (a == null || b == null) continue;
      for (var d = d0(a); !d.isAfter(d0(b)); d = d.add(const Duration(days: 1))) {
        holidayDays.add(d);
      }
    }
    var schoolDays = 0, daysLeft = 0;
    final today = d0(DateTime.now());
    for (var d = d0(start); !d.isAfter(d0(end)); d = d.add(const Duration(days: 1))) {
      final open = d.weekday <= 5 && !holidayDays.contains(d);
      if (open) {
        schoolDays++;
        if (!d.isBefore(today)) daysLeft++;
      }
    }
    final weeks = ((end.difference(start).inDays + 1) / 7).ceil();
    final inTerm = !today.isBefore(d0(start)) && !today.isAfter(d0(end));
    DateTime? nextStart;
    for (final x in _terms) {
      final a = _parse(x['start_date']?.toString());
      if (a != null && a.isAfter(end) && (nextStart == null || a.isBefore(nextStart))) nextStart = a;
    }

    children.add(Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(term['name'].toString(), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('${_nice(start.toIso8601String())} to ${_nice(end.toIso8601String())}', style: t.bodyMedium),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _chip(context, '$weeks weeks'),
            _chip(context, '$schoolDays school days'),
            _chip(context, '${_holidays.length} holiday${_holidays.length == 1 ? '' : 's'}'),
            if (inTerm) _chip(context, '$daysLeft school days left'),
          ]),
        ]),
      ),
    ));
    children.add(const SizedBox(height: 12));

    // month grids
    var m = DateTime(start.year, start.month);
    final last = DateTime(end.year, end.month);
    const names = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    while (!m.isAfter(last)) {
      final first = m;
      final daysIn = DateTime(m.year, m.month + 1, 0).day;
      final lead = first.weekday - 1;
      final cells = <Widget>[];
      for (var i = 0; i < lead; i++) {
        cells.add(const SizedBox.shrink());
      }
      for (var day = 1; day <= daysIn; day++) {
        final d = DateTime(m.year, m.month, day);
        final within = !d.isBefore(d0(start)) && !d.isAfter(d0(end));
        final isEdge = d == d0(start) || d == d0(end);
        final hol = holidayDays.contains(d);
        final weekend = d.weekday > 5;
        Color? bg;
        Color fg = cs.onSurface;
        if (within && hol) {
          bg = Colors.orange.shade600;
          fg = Colors.white;
        } else if (isEdge) {
          bg = cs.primary;
          fg = cs.onPrimary;
        } else if (within && !weekend) {
          bg = cs.primaryContainer;
        } else if (!within || weekend) {
          fg = cs.onSurfaceVariant.withValues(alpha: 0.55);
        }
        final cell = Container(
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: d == today ? Border.all(color: cs.onSurface, width: 1.6) : null,
          ),
          child: Text('$day', style: TextStyle(fontSize: 12.5, fontWeight: (isEdge || hol) ? FontWeight.w800 : FontWeight.w500, color: fg)),
        );
        cells.add((within && hol) ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _showHoliday(d), child: cell) : cell);
      }
      children.add(Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text('${names[m.month - 1]} ${m.year}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            ),
            Row(children: [
              for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(child: Center(child: Text(w, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)))),
            ]),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.15,
              children: cells,
            ),
          ]),
        ),
      ));
      children.add(const SizedBox(height: 8));
      m = DateTime(m.year, m.month + 1);
    }

    children.add(Wrap(spacing: 14, runSpacing: 6, children: [
      _legend(cs.primary, 'Term opens / closes'),
      _legend(cs.primaryContainer, 'School day'),
      _legend(Colors.orange.shade600, 'Holiday (tap for details)'),
    ]));
    children.add(const SizedBox(height: 16));
    children.add(Text('Key dates', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)));
    children.add(const SizedBox(height: 6));
    final keys = <(DateTime, String)>[
      (start, 'Term opens'),
      for (final h in _holidays)
        if (_parse(h['start_date']?.toString()) != null) (_parse(h['start_date']!.toString())!, h['name'].toString()),
      (end, 'Term closes'),
      if (nextStart != null) (nextStart, 'Next term begins'),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final k in keys) {
      children.add(ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.event, color: cs.primary),
        title: Text(k.$2),
        trailing: Text(_nice(k.$1.toIso8601String()), style: TextStyle(color: cs.onSurfaceVariant)),
      ));
    }
    children.add(Text('Change term dates in Session and term, and add holidays in the Holidays tab.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: children);
  }

  Widget _chip(BuildContext context, String text) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onPrimaryContainer)),
    );
  }

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ]);

  @override
  Widget build(BuildContext context) {
    final onHolidays = _tabs.index == 1;
    return Scaffold(
      appBar: AppBar(
        title: const Text('School calendar'),
        actions: [
          PdfButton(
            path: 'academics/holidays/pdf',
            dialogTitle: 'Save school calendar',
            enabled: !_loading && _error == null,
            query: () => {if (_sessionId != null) 'session_id': _sessionId, if (_termId != null) 'term_id': _termId},
          ),
        ],
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Calendar'), Tab(text: 'Holidays'), Tab(text: 'Weekly')]),
      ),
      floatingActionButton: (_loading || _error != null || !onHolidays)
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : () => _holidayForm(),
              icon: const Icon(Icons.add),
              label: const Text('Add holiday'),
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
                  Expanded(child: TabBarView(controller: _tabs, children: [_calendarTab(), _holidaysTab(), _weeksTab()])),
                ]),
    );
  }
}

class _HolidayForm extends StatefulWidget {
  final Map<String, dynamic>? holiday;
  const _HolidayForm({this.holiday});

  @override
  State<_HolidayForm> createState() => _HolidayFormState();
}

class _HolidayFormState extends State<_HolidayForm> {
  late final TextEditingController _name;
  DateTime? _start;
  DateTime? _end;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final h = widget.holiday;
    _name = TextEditingController(text: h?['name']?.toString() ?? '');
    _start = _parse(h?['start_date']?.toString());
    _end = _parse(h?['end_date']?.toString());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final init = (start ? _start : _end) ?? _start ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: init.year < 2000 ? DateTime.now() : init,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) {
      setState(() {
        if (start) {
          _start = d;
          if (_end != null && _end!.isBefore(d)) _end = null;
        } else {
          _end = d;
        }
      });
    }
  }

  void _save() {
    final n = _name.text.trim();
    if (n.isEmpty) return setState(() => _problem = 'Enter the holiday name.');
    if (_start == null) return setState(() => _problem = 'Choose the start date.');
    if (_end != null && _end!.isBefore(_start!)) return setState(() => _problem = 'The end date cannot be before the start date.');
    Navigator.pop(context, {'name': n, 'start_date': _ymd(_start!), 'end_date': _ymd(_end ?? _start!)});
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.holiday == null ? 'Add holiday' : 'Edit holiday', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: _name, maxLength: 255, decoration: const InputDecoration(labelText: 'Holiday name')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _pick(true),
            icon: const Icon(Icons.event),
            label: Text('Start: ${_start == null ? 'choose a date' : _nice(_ymd(_start!))}'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _pick(false),
            icon: const Icon(Icons.event_available),
            label: Text('End: ${_end == null ? 'same day (optional)' : _nice(_ymd(_end!))}'),
          ),
          if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ]),
      ),
    );
  }
}

