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
  /// True for everyone except the admin: the same calendar, with no add, edit, delete or PDF buttons.
  final bool readOnly;
  const SettingsCalendarScreen({super.key, this.readOnly = false});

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
    final text = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Week ${w['week']} activity', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(
                controller: c,
                autofocus: true,
                minLines: 4,
                maxLines: 6,
                maxLength: 2000,
                onChanged: (_) => set(() {}),
                decoration: const InputDecoration(labelText: 'Activity', hintText: 'What is happening this week?', alignLabelWithHint: true),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel'))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save'))),
              ]),
            ]),
          ),
        ),
      ),
    );
    if (text == null || _termId == null) return;
    await _post('academics/weekly-activities', {'term_id': _termId, 'week': w['week'], 'activity': text});
  }

  BoxDecoration _cardBox(ColorScheme cs, {bool on = false}) => BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: on ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6), width: on ? 1.6 : 1),
      );

  Widget _weeksTab() {
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 32), children: [
      _pickers(),
      const SizedBox(height: 14),
      if (_weeks.isEmpty)
        const ErrorBox('No weeks to show. Set the term start and end dates in Session and term first.')
      else
        for (final w in _weeks)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
            decoration: _cardBox(cs, on: w['current'] == true),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.calendar_month_outlined, color: cs.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Week ${w['week']}${w['current'] == true ? '  (this week)' : ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                  Text('${_nice('${w['start']}')} - ${_nice('${w['end']}')}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                  const SizedBox(height: 2),
                  Text('${w['activity']}'.isNotEmpty ? '${w['activity']}' : 'No activity set for this week.',
                      style: TextStyle(fontSize: 13.5, color: '${w['activity']}'.isNotEmpty ? cs.onSurface : cs.onSurfaceVariant)),
                  if ((w['holidays'] as List?)?.isNotEmpty == true) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final h in (w['holidays'] as List))
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.orange.shade300),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.beach_access, size: 15, color: Colors.orange.shade800),
                            const SizedBox(width: 6),
                            Flexible(child: Text('$h', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                          ]),
                        ),
                    ]),
                  ],
                ]),
              ),
              if (!widget.readOnly)
                IconButton(
                  tooltip: 'Edit activity',
                  icon: Icon(Icons.edit_outlined, size: 20, color: cs.primary),
                  onPressed: _busy ? null : () => _editWeek(w),
                ),
            ]),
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
    showAppSheet<void>(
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
              if (!widget.readOnly)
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
    final r = await showAppSheet<Map<String, dynamic>>(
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
    final cs = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: cs.error.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(Icons.delete_outline, color: cs.error, size: 30),
            ),
            const SizedBox(height: 14),
            const Text('Delete holiday?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('${h['name']} (${h['days']} day${h['days'] == 1 ? '' : 's'}) will be removed. Attendance can be taken on those days again.',
                textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (ok == true) await _post('academics/holidays', {'action': 'delete', 'ids': h['ids']});
  }

  Widget _holidaysTab() {
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 96), children: [
      _pickers(),
      const SizedBox(height: 16),
      if (!_termDatesSet)
        const ErrorBox('This term has no start and end dates yet. Set them in Session and term first, then holidays for the term will show here.')
      else if (_holidays.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 8),
          child: Column(children: [
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), shape: BoxShape.circle),
              child: Icon(Icons.calendar_month_outlined, size: 56, color: cs.primary),
            ),
            const SizedBox(height: 18),
            const Text('No holidays in this term.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('Attendance cannot be taken on a holiday.', style: TextStyle(color: cs.onSurfaceVariant)),
            if (!widget.readOnly) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(200, 50)),
                onPressed: _busy ? null : () => _holidayForm(),
                icon: const Icon(Icons.add),
                label: const Text('Add holiday'),
              ),
            ],
          ]),
        )
      else ...[
        for (final h in _holidays)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
            decoration: _cardBox(cs),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.beach_access, color: Colors.orange.shade700),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(h['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(
                    h['start_date'] == h['end_date']
                        ? _nice(h['start_date'].toString())
                        : '${_nice(h['start_date'].toString())} - ${_nice(h['end_date'].toString())}\n(${h['days']} days)',
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                ]),
              ),
              if (!widget.readOnly)
                PopupMenuButton<String>(
                  enabled: !_busy,
                  onSelected: (v) => v == 'edit' ? _holidayForm(h) : _deleteHoliday(h),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: cs.error))),
                  ],
                ),
            ]),
          ),
        Row(children: [
          Icon(Icons.info_outline, size: 16, color: cs.onSurfaceVariant),
          const SizedBox(width: 6),
          Text('Attendance cannot be taken on a holiday.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
        ]),
      ],
    ]);
  }

  Widget _pickers() {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: PickCard<int>(
          value: _sessionId,
          label: 'Session',
          icon: Icons.calendar_month_outlined,
          items: [for (final s in _sessions) DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))],
          onChanged: _busy
              ? null
              : (v) {
                  if (v == null) return;
                  setState(() {
                    _sessionId = v;
                    _termId = null;
                    _month = null;
                  });
                  _reloadHolidays();
                },
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: PickCard<int>(
          value: _termsOfSession.any((t) => t['id'] == _termId) ? _termId : null,
          label: 'Term',
          icon: Icons.layers_outlined,
          items: [for (final t in _termsOfSession) DropdownMenuItem(value: t['id'] as int, child: Text(t['name'].toString()))],
          onChanged: _busy
              ? null
              : (v) {
                  if (v == null) return;
                  setState(() {
                    _termId = v;
                    _month = null;
                  });
                  _reloadHolidays();
                },
        ),
      ),
    ]);
  }

  DateTime? _month;

  Widget _stat(ColorScheme cs, IconData icon, String value, String label) => Expanded(
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: cs.primary, size: 22),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Text(label, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
          ]),
        ]),
      );

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(5))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ]);

  /// The school year as a calendar: term dates, holidays and school days for the chosen term.
  Widget _calendarTab() {
    final cs = Theme.of(context).colorScheme;
    Map<String, dynamic>? term;
    for (final x in _terms) {
      if (x['id'] == _termId) term = x;
    }
    final start = _parse(term?['start_date']?.toString());
    final end = _parse(term?['end_date']?.toString());
    final children = <Widget>[_pickers(), const SizedBox(height: 14)];
    if (term == null || !_termDatesSet || start == null || end == null || end.isBefore(start)) {
      children.add(const ErrorBox('This term has no start and end dates yet. Set them in Session and term first, then the calendar will show here.'));
      return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 32), children: children);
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
    var schoolDays = 0;
    final today = d0(DateTime.now());
    for (var d = d0(start); !d.isAfter(d0(end)); d = d.add(const Duration(days: 1))) {
      if (d.weekday <= 5 && !holidayDays.contains(d)) schoolDays++;
    }
    final weeks = ((end.difference(start).inDays + 1) / 7).ceil();
    DateTime? nextStart;
    for (final x in _terms) {
      final a = _parse(x['start_date']?.toString());
      if (a != null && a.isAfter(end) && (nextStart == null || a.isBefore(nextStart))) nextStart = a;
    }
    final firstM = DateTime(start.year, start.month);
    final lastM = DateTime(end.year, end.month);
    var m = _month ?? (!today.isBefore(d0(start)) && !today.isAfter(d0(end)) ? DateTime(today.year, today.month) : firstM);
    if (m.isBefore(firstM)) m = firstM;
    if (m.isAfter(lastM)) m = lastM;

    children.add(Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardBox(cs),
      child: Column(children: [
        Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.calendar_month_outlined, color: cs.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(term['name'].toString(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('${_nice(start.toIso8601String())} - ${_nice(end.toIso8601String())}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            ]),
          ),
        ]),
        const Divider(height: 22),
        Row(children: [
          _stat(cs, Icons.date_range_outlined, '$weeks', 'Weeks'),
          Container(width: 1, height: 32, color: cs.outlineVariant),
          _stat(cs, Icons.menu_book_outlined, '$schoolDays', 'School days'),
          Container(width: 1, height: 32, color: cs.outlineVariant),
          _stat(cs, Icons.beach_access_outlined, '${_holidays.length}', 'Holidays'),
        ]),
      ]),
    ));
    children.add(const SizedBox(height: 12));

    const names = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    final daysIn = DateTime(m.year, m.month + 1, 0).day;
    final lead = m.weekday - 1;
    final cells = <Widget>[for (var i = 0; i < lead; i++) const SizedBox.shrink()];
    for (var day = 1; day <= daysIn; day++) {
      final d = DateTime(m.year, m.month, day);
      final within = !d.isBefore(d0(start)) && !d.isAfter(d0(end));
      final isEdge = d == d0(start) || d == d0(end);
      final hol = holidayDays.contains(d);
      final weekend = d.weekday > 5;
      Color? bg;
      Color fg = cs.onSurface;
      if (within && hol) {
        bg = Colors.orange.shade500;
        fg = Colors.white;
      } else if (isEdge) {
        bg = cs.primary;
        fg = cs.onPrimary;
      } else if (within && !weekend) {
        bg = cs.primary.withValues(alpha: 0.12);
      } else {
        fg = cs.onSurfaceVariant.withValues(alpha: 0.6);
      }
      final cell = Container(
        margin: const EdgeInsets.all(2.5),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: d == today ? Border.all(color: cs.onSurface, width: 1.5) : null),
        child: Text('$day', style: TextStyle(fontSize: 13, fontWeight: (isEdge || hol) ? FontWeight.w800 : FontWeight.w500, color: fg)),
      );
      cells.add((within && hol) ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _showHoliday(d), child: cell) : cell);
    }
    children.add(Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
      decoration: _cardBox(cs),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.only(left: 4), child: Text('${names[m.month - 1]} ${m.year}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)))),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: m.isAfter(firstM) ? () => setState(() => _month = DateTime(m.year, m.month - 1)) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: m.isBefore(lastM) ? () => setState(() => _month = DateTime(m.year, m.month + 1)) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
        Row(children: [
          for (final w in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
            Expanded(child: Center(child: Text(w, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)))),
        ]),
        const SizedBox(height: 4),
        GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), childAspectRatio: 1.1, children: cells),
      ]),
    ));
    children.add(const SizedBox(height: 12));
    children.add(Wrap(spacing: 14, runSpacing: 6, children: [
      _legend(cs.primary, 'Term opens / closes'),
      _legend(cs.primary.withValues(alpha: 0.12), 'School day'),
      _legend(Colors.orange.shade500, 'Holiday (tap for details)'),
    ]));
    children.add(const SizedBox(height: 16));
    children.add(const Text('Key dates', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)));
    children.add(const SizedBox(height: 8));
    final keys = <(DateTime, String)>[
      (start, 'Term opens'),
      for (final h in _holidays)
        if (_parse(h['start_date']?.toString()) != null) (_parse(h['start_date']!.toString())!, h['name'].toString()),
      (end, 'Term closes'),
      if (nextStart != null) (nextStart, 'Next term begins'),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    children.add(Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: _cardBox(cs),
      child: Column(children: [
        for (var i = 0; i < keys.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(children: [
              Icon(Icons.event_outlined, color: cs.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(keys[i].$2, maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text(_nice(keys[i].$1.toIso8601String()), style: TextStyle(color: cs.onSurfaceVariant)),
            ]),
          ),
        ],
      ]),
    ));
    children.add(const SizedBox(height: 8));
    children.add(Text('Change term dates in Session and term, and add holidays in the Holidays tab.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 32), children: children);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final onHolidays = _tabs.index == 1;
    const labels = ['Calendar', 'Holidays', 'Weekly'];
    return Scaffold(
      floatingActionButton: (widget.readOnly || _loading || _error != null || !onHolidays || _holidays.isEmpty)
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : () => _holidayForm(),
              icon: const Icon(Icons.add),
              label: const Text('Add holiday'),
            ),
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
                const Expanded(child: Text('School Calendar', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
                if (!widget.readOnly)
                Container(
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: PdfButton(color: Colors.white, 
                    path: 'academics/holidays/pdf',
                    dialogTitle: 'Save school calendar',
                    enabled: !_loading && _error == null,
                    query: () => {if (_sessionId != null) 'session_id': _sessionId, if (_termId != null) 'term_id': _termId},
                  ),
                ),
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _tabs.animateTo(i),
                  child: Container(
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: _tabs.index == i ? cs.primary : Colors.transparent, borderRadius: BorderRadius.circular(20)),
                    child: Text(labels[i], style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: _tabs.index == i ? cs.onPrimary : cs.onSurface)),
                  ),
                ),
              ),
            ],
          ]),
        ),
        Expanded(
          child: _loading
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
        ),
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
  bool _range = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final h = widget.holiday;
    _name = TextEditingController(text: h?['name']?.toString() ?? '');
    _start = _parse(h?['start_date']?.toString());
    _end = _parse(h?['end_date']?.toString());
    _range = _start != null && _end != null && _end != _start;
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
    if (_start == null) return setState(() => _problem = 'Choose the date.');
    if (_range && _end == null) return setState(() => _problem = 'Choose the end date.');
    if (_range && _end!.isBefore(_start!)) return setState(() => _problem = 'The end date cannot be before the start date.');
    Navigator.pop(context, {'name': n, 'start_date': _ymd(_start!), 'end_date': _ymd(_range ? _end! : _start!)});
  }

  Widget _dateBox(ColorScheme cs, String label, DateTime? v, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Row(children: [
            Icon(Icons.event_outlined, color: cs.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(v == null ? label : _nice(_ymd(v)), style: TextStyle(fontWeight: v == null ? FontWeight.w400 : FontWeight.w700, color: v == null ? cs.onSurfaceVariant : cs.onSurface))),
          ]),
        ),
      );

  Widget _seg(ColorScheme cs, String label, bool on, VoidCallback onTap) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? cs.primary : Colors.transparent, borderRadius: BorderRadius.circular(18)),
            child: Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: on ? cs.onPrimary : cs.onSurface)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.holiday == null ? 'Add holiday' : 'Edit holiday', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          TextField(controller: _name, maxLength: 255, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Title', hintText: 'e.g. Independence Day', counterText: '')),
          const SizedBox(height: 12),
          Text('Date or range', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(21), border: Border.all(color: cs.outlineVariant)),
            child: Row(children: [
              _seg(cs, 'Single date', !_range, () => setState(() => _range = false)),
              _seg(cs, 'Date range', _range, () => setState(() => _range = true)),
            ]),
          ),
          const SizedBox(height: 10),
          _dateBox(cs, _range ? 'Start date' : 'Select date', _start, () => _pick(true)),
          if (_range) ...[
            const SizedBox(height: 10),
            _dateBox(cs, 'End date', _end, () => _pick(false)),
          ],
          if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: _save, child: const Text('Save'))),
          ]),
        ]),
      ),
    );
  }
}
