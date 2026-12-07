import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

String _day(dynamic v) {
  final s = '${v ?? ''}';
  return s.length >= 16 ? s.substring(0, 16) : s;
}

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Future<bool> _confirm(BuildContext context, String title, String body) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes, continue')),
      ],
    ),
  );
  return r == true;
}

/// Who a message is for. Sent to the API as {group, mode, roles, classes, ids}.
class _Audience {
  String group;
  String mode = 'all';
  final Set<String> roles = {};
  final Set<int> classes = {};
  final Set<int> ids = {};
  _Audience(this.group);

  Map<String, dynamic> toJson() => {'group': group, 'mode': mode, 'roles': roles.toList(), 'classes': classes.toList(), 'ids': ids.toList()};
}

/// Picker used by Announcements and Bulk SMS.
class _AudienceBox extends ConsumerStatefulWidget {
  final _Audience audience;
  final bool allowStudents;
  final List<Map<String, dynamic>> classes, staff;
  final List<String> roles;
  final VoidCallback onChanged;
  const _AudienceBox({required this.audience, required this.allowStudents, required this.classes, required this.staff, required this.roles, required this.onChanged});

  @override
  ConsumerState<_AudienceBox> createState() => _AudienceBoxState();
}

class _AudienceBoxState extends ConsumerState<_AudienceBox> {
  int? _filterClass;
  List<Map<String, dynamic>> _people = [];
  bool _loadingPeople = false;

  _Audience get a => widget.audience;

  Future<void> _loadPeople() async {
    if (_filterClass == null) return;
    setState(() => _loadingPeople = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'comms/people', query: {'type': a.group, 'class_id': _filterClass}) as Map);
      _people = _maps(d['people']);
    } catch (_) {
      _people = [];
    }
    if (mounted) setState(() => _loadingPeople = false);
  }

  List<DropdownMenuItem<String>> get _modeItems => a.group == 'staff'
      ? const [DropdownMenuItem(value: 'all', child: Text('All staff')), DropdownMenuItem(value: 'role', child: Text('By role')), DropdownMenuItem(value: 'specific', child: Text('Specific staff'))]
      : [
          DropdownMenuItem(value: 'all', child: Text(a.group == 'parent' ? 'All parents' : 'All students')),
          DropdownMenuItem(value: 'class', child: Text(a.group == 'parent' ? 'Parents of a class' : 'Specific classes')),
          DropdownMenuItem(value: 'specific', child: Text(a.group == 'parent' ? 'Specific parents' : 'Specific students')),
        ];

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final groups = widget.allowStudents ? ['staff', 'student', 'parent'] : ['staff', 'parent'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SegmentedButton<String>(
        segments: [for (final g in groups) ButtonSegment(value: g, label: Text(g == 'staff' ? 'Staff' : (g == 'student' ? 'Students' : 'Parents')))],
        selected: {a.group},
        onSelectionChanged: (s) {
          a.group = s.first;
          a.mode = 'all';
          a.roles.clear();
          a.classes.clear();
          a.ids.clear();
          _people = [];
          _filterClass = null;
          _changed();
        },
      ),
      const SizedBox(height: 12),
      PickField<String>(
        value: a.mode,
        decoration: const InputDecoration(labelText: 'Send to'),
        items: _modeItems,
        onChanged: (v) {
          a.mode = v ?? 'all';
          a.ids.clear();
          _changed();
        },
      ),
      if (a.mode == 'role') ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final r in widget.roles)
            FilterChip(label: Text(r), selected: a.roles.contains(r), onSelected: (v) { v ? a.roles.add(r) : a.roles.remove(r); _changed(); }),
        ]),
      ],
      if (a.mode == 'class') ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final c in widget.classes)
            FilterChip(label: Text('${c['name']}'), selected: a.classes.contains(_i(c['id'])), onSelected: (v) { v ? a.classes.add(_i(c['id'])) : a.classes.remove(_i(c['id'])); _changed(); }),
        ]),
      ],
      if (a.mode == 'specific') ...[
        const SizedBox(height: 8),
        if (a.group != 'staff') ...[
          PickField<int?>(
            value: _filterClass,
            decoration: const InputDecoration(labelText: 'Find in class'),
            items: widget.classes.map((c) => DropdownMenuItem<int?>(value: _i(c['id']), child: Text('${c['name']}'))).toList(),
            onChanged: (v) {
              setState(() => _filterClass = v);
              _loadPeople();
            },
          ),
          const SizedBox(height: 8),
        ],
        Text('${a.ids.length} selected', style: Theme.of(context).textTheme.bodySmall),
        if (_loadingPeople) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: ListView(shrinkWrap: true, children: [
            for (final p in (a.group == 'staff' ? widget.staff : _people))
              CheckboxListTile(
                dense: true,
                value: a.ids.contains(_i(p['id'])),
                onChanged: (v) { v == true ? a.ids.add(_i(p['id'])) : a.ids.remove(_i(p['id'])); _changed(); },
                title: Text('${p['name']}'),
              ),
          ]),
        ),
      ],
    ]);
  }
}

// ───────────────────────── Announcements ─────────────────────────

class AnnouncementsScreen extends ConsumerStatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  ConsumerState<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends ConsumerState<AnnouncementsScreen> {
  List<Map<String, dynamic>> _items = [], _classes = [], _staff = [];
  List<String> _roles = [];
  bool _loading = true, _busy = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'announcements') as Map);
      _items = _maps(d['announcements']);
      _classes = _maps(d['classes']);
      _staff = _maps(d['staff']);
      _roles = ((d['roles'] as List?) ?? const []).map((e) => '$e').toList();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _delete(Map<String, dynamic> a) async {
    final ok = await _confirm(context, 'Delete announcement', 'Delete "${a['title']}"? People will no longer see it.');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await _ctrl.authed('POST', 'announcements/delete', body: {'id': a['id']});
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not delete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _compose([Map<String, dynamic>? edit]) async {
    final done = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _ComposeAnnouncementScreen(edit: edit, classes: _classes, staff: _staff, roles: _roles),
    ));
    if (done == true) _load();
  }

  Color _typeColor(String t) => t == 'danger' ? Colors.red.shade700 : (t == 'warning' ? Colors.orange.shade800 : (t == 'success' ? Colors.green.shade700 : Colors.blue.shade700));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Announcements')),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _compose(), icon: const Icon(Icons.campaign), label: const Text('New')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _items.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No announcements yet. Tap New to send one.'))),
          for (final a in _items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(Icons.campaign, color: _typeColor('${a['type']}'), size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${a['title']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                    ]),
                    const SizedBox(height: 4),
                    Text('${a['audience']} · ${_day(a['created_at'])}', style: t.bodySmall),
                    const SizedBox(height: 6),
                    Text('${a['message']}', maxLines: 4, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    Text('${a['reads']} read${a['must_read'] == true ? ' · must read' : ''}${a['expires_at'] != null ? ' · expires ${_day(a['expires_at'])}' : ''}', style: t.bodySmall),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, children: [
                      OutlinedButton(onPressed: _busy ? null : () => _compose(a), child: const Text('Edit and resend')),
                      TextButton(onPressed: _busy ? null : () => _delete(a), child: const Text('Delete')),
                    ]),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ComposeAnnouncementScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? edit;
  final List<Map<String, dynamic>> classes, staff;
  final List<String> roles;
  const _ComposeAnnouncementScreen({required this.edit, required this.classes, required this.staff, required this.roles});

  @override
  ConsumerState<_ComposeAnnouncementScreen> createState() => _ComposeAnnouncementScreenState();
}

class _ComposeAnnouncementScreenState extends ConsumerState<_ComposeAnnouncementScreen> {
  final _aud = _Audience('parent');
  final _title = TextEditingController(), _message = TextEditingController(), _btnText = TextEditingController(), _btnLink = TextEditingController();
  String _type = 'info';
  bool _must = false, _busy = false;
  int _timer = 0;
  DateTime? _expires;

  bool get _editing => widget.edit != null;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      _title.text = '${e['title']}';
      _message.text = '${e['message']}';
      _type = '${e['type']}';
      _must = e['must_read'] == true;
      _timer = _i(e['min_reading_time']);
      _btnText.text = '${e['action_text'] ?? ''}';
      _btnLink.text = '${e['action_link'] ?? ''}';
      final x = DateTime.tryParse('${e['expires_at'] ?? ''}');
      _expires = x;
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _message, _btnText, _btnLink]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (_title.text.trim().isEmpty || _message.text.trim().isEmpty) return _say(context, 'Enter a title and a message.');
    if (_aud.mode == 'role' && _aud.roles.isEmpty && !_editing) return _say(context, 'Choose at least one role.');
    if (_aud.mode == 'class' && _aud.classes.isEmpty && !_editing) return _say(context, 'Choose at least one class.');
    if (_aud.mode == 'specific' && _aud.ids.isEmpty && !_editing) return _say(context, 'Choose at least one person.');
    final ok = await _confirm(context, _editing ? 'Update and resend' : 'Send announcement', _editing ? 'Everyone will see it as new again.' : 'Send this announcement now?');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'announcements/save', body: {
        if (_editing) 'id': widget.edit!['id'],
        'title': _title.text.trim(),
        'message': _message.text.trim(),
        'type': _type,
        'is_must_read': _must,
        'min_reading_time': _timer,
        if (_expires != null) 'expires_at': _expires!.toIso8601String(),
        'action_btn_text': _btnText.text.trim(),
        'action_link': _btnLink.text.trim(),
        if (!_editing) 'audience': _aud.toJson(),
      }) as Map);
      if (mounted) {
        _say(context, '${r['message'] ?? 'Sent.'}');
        Navigator.pop(context, true);
      }
      return;
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not send. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pickExpiry() async {
    final d = await showDatePicker(context: context, initialDate: _expires ?? DateTime.now().add(const Duration(days: 7)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 730)));
    if (d != null) setState(() => _expires = DateTime(d.year, d.month, d.day, 23, 59));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Edit announcement' : 'New announcement')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!_editing) ...[
          _AudienceBox(audience: _aud, allowStudents: true, classes: widget.classes, staff: widget.staff, roles: widget.roles, onChanged: () => setState(() {})),
          const SizedBox(height: 16),
        ] else
          const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('The audience cannot be changed. To reach different people, send a new announcement.')),
        TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
        const SizedBox(height: 12),
        TextField(controller: _message, maxLines: 5, decoration: const InputDecoration(labelText: 'Message')),
        const SizedBox(height: 12),
        PickField<String>(
          value: _type,
          decoration: const InputDecoration(labelText: 'Style'),
          items: const [
            DropdownMenuItem(value: 'info', child: Text('Information')),
            DropdownMenuItem(value: 'success', child: Text('Good news')),
            DropdownMenuItem(value: 'warning', child: Text('Warning')),
            DropdownMenuItem(value: 'danger', child: Text('Urgent')),
          ],
          onChanged: (v) => setState(() => _type = v ?? 'info'),
        ),
        const SizedBox(height: 8),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Must read before continuing'), value: _must, onChanged: (v) => setState(() => _must = v)),
        if (_must)
          PickField<int>(
            value: _timer,
            decoration: const InputDecoration(labelText: 'Minimum reading time'),
            items: const [0, 5, 10, 20, 30, 60].map((s) => DropdownMenuItem<int>(value: s, child: Text(s == 0 ? 'No wait' : '$s seconds'))).toList(),
            onChanged: (v) => setState(() => _timer = v ?? 0),
          ),
        const SizedBox(height: 12),
        InkWell(
          onTap: _pickExpiry,
          child: InputDecorator(
            decoration: InputDecoration(labelText: 'Expires (optional)', suffixIcon: _expires == null ? const Icon(Icons.calendar_today_outlined, size: 20) : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _expires = null))),
            child: Text(_expires == null ? 'Never' : _expires!.toIso8601String().substring(0, 10)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(controller: _btnText, decoration: const InputDecoration(labelText: 'Button text (optional)')),
        const SizedBox(height: 12),
        TextField(controller: _btnLink, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Button link (https://...)')),
        const SizedBox(height: 20),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _send, child: Text(_editing ? 'Update and resend' : 'Send announcement'))),
      ]),
    );
  }
}

// ───────────────────────── Send bulk SMS ─────────────────────────

class BulkSmsScreen extends ConsumerStatefulWidget {
  const BulkSmsScreen({super.key});

  @override
  ConsumerState<BulkSmsScreen> createState() => _BulkSmsScreenState();
}

class _BulkSmsScreenState extends ConsumerState<BulkSmsScreen> {
  final _aud = _Audience('parent');
  final _msg = TextEditingController();
  List<Map<String, dynamic>> _classes = [], _staff = [];
  List<String> _roles = [];
  Map<String, dynamic>? _preview;
  bool _loading = true, _busy = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'announcements') as Map);
      _classes = _maps(d['classes']);
      _staff = _maps(d['staff']);
      _roles = ((d['roles'] as List?) ?? const []).map((e) => '$e').toList();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  bool get _audienceReady =>
      _aud.mode == 'all' || (_aud.mode == 'role' && _aud.roles.isNotEmpty) || (_aud.mode == 'class' && _aud.classes.isNotEmpty) || (_aud.mode == 'specific' && _aud.ids.isNotEmpty);

  Future<void> _check() async {
    if (!_audienceReady) return _say(context, 'Choose who should get the text.');
    setState(() => _busy = true);
    try {
      _preview = Map<String, dynamic>.from(await _ctrl.authed('POST', 'sms/preview', body: {'audience': _aud.toJson(), 'message': _msg.text}) as Map);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not check. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _send() async {
    if (!_audienceReady) return _say(context, 'Choose who should get the text.');
    if (_msg.text.trim().isEmpty) return _say(context, 'Message content cannot be empty.');
    await _check();
    final p = _preview;
    if (p == null) return;
    if (_i(p['recipients']) == 0) return _say(context, 'No valid phone numbers for the chosen people.');
    if (!mounted) return;
    final ok = await _confirm(context, 'Send SMS',
        'Send to ${p['recipients']} people? This uses about ${p['units']} units. You have ${p['balance_units']} units.${_i(p['invalid']) > 0 ? ' ${p['invalid']} people have no usable number and will be skipped.' : ''}');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', 'sms/send', body: {'audience': _aud.toJson(), 'message': _msg.text.trim()}) as Map);
      if (mounted) {
        _say(context, '${r['message'] ?? 'Sent.'}');
        _msg.clear();
        _preview = null;
      }
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not send. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final len = _msg.text.length;
    final pages = len == 0 ? 0 : (len / 160).ceil();
    return Scaffold(
      appBar: AppBar(title: const Text('Send bulk SMS')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (_error != null) ErrorBox(_error!),
              _AudienceBox(audience: _aud, allowStudents: false, classes: _classes, staff: _staff, roles: _roles, onChanged: () => setState(() => _preview = null)),
              const SizedBox(height: 16),
              TextField(controller: _msg, maxLines: 5, onChanged: (_) => setState(() => _preview = null), decoration: const InputDecoration(labelText: 'Message')),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('$len characters · $pages SMS page${pages == 1 ? '' : 's'} per person', style: t.bodySmall),
              ),
              const SizedBox(height: 12),
              if (_preview != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${_preview!['recipients']} people will get this', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                      Text('About ${_preview!['units']} units · balance ${_preview!['balance_units']} units', style: t.bodyMedium),
                      if (_i(_preview!['invalid']) > 0) Text('${_preview!['invalid']} skipped: no usable number', style: t.bodySmall),
                    ]),
                  ),
                ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: _busy ? null : _check, child: const Text('Check cost'))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton(onPressed: _busy ? null : _send, child: const Text('Send'))),
              ]),
            ]),
    );
  }
}

// ───────────────────────── SMS history ─────────────────────────

class SmsHistoryScreen extends ConsumerStatefulWidget {
  const SmsHistoryScreen({super.key});

  @override
  ConsumerState<SmsHistoryScreen> createState() => _SmsHistoryScreenState();
}

class _SmsHistoryScreenState extends ConsumerState<SmsHistoryScreen> {
  List<Map<String, dynamic>> _logs = [];
  final _search = TextEditingController();
  String _group = '';
  int _page = 1, _pages = 1, _total = 0;
  num _units = 0;
  bool _loading = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'sms/history', query: {
        if (_search.text.trim().isNotEmpty) 'search': _search.text.trim(),
        if (_group.isNotEmpty) 'group': _group,
        'page': _page,
      }) as Map);
      _logs = _maps(d['logs']);
      _pages = _i(d['pages']);
      _total = _i(d['total']);
      _units = d['total_units'] as num;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _invalid() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'sms/invalid-contacts') as Map);
      final rows = _maps(d['contacts']);
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (c) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
            Text('Contacts with no usable number (${rows.length})', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (rows.isEmpty) const Text('Every staff member and parent has a usable number.'),
            for (final r in rows) ListTile(dense: true, title: Text('${r['name']}'), subtitle: Text('${r['type']} · ${r['info']}'), trailing: Text('${r['phone']}')),
          ]),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not load. Check your connection.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('SMS history'), actions: [IconButton(tooltip: 'Contacts without a number', onPressed: _invalid, icon: const Icon(Icons.person_off_outlined))]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) { _page = 1; _load(); },
            decoration: InputDecoration(labelText: 'Search messages', suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: () { _page = 1; _load(); })),
          ),
          const SizedBox(height: 12),
          PickField<String>(
            value: _group,
            decoration: const InputDecoration(labelText: 'Sent to'),
            items: const [DropdownMenuItem(value: '', child: Text('Everyone')), DropdownMenuItem(value: 'staff', child: Text('Staff')), DropdownMenuItem(value: 'parent', child: Text('Parents'))],
            onChanged: (v) { setState(() => _group = v ?? ''); _page = 1; _load(); },
          ),
          const SizedBox(height: 10),
          Text('$_total messages · ${_units.toStringAsFixed(0)} units used', style: t.bodySmall),
          const SizedBox(height: 8),
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _logs.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No messages found.'))),
          for (final l in _logs)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${l['audience']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    Text('${_day(l['sent_at'])} · ${l['recipients']} recipients · ${(l['units'] as num).toStringAsFixed(0)} units · by ${l['sender']}', style: t.bodySmall),
                    const SizedBox(height: 6),
                    Text('${l['message']}'),
                  ]),
                ),
              ),
            ),
          if (_pages > 1)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(onPressed: _page > 1 ? () { _page--; _load(); } : null, icon: const Icon(Icons.chevron_left)),
              Text('Page $_page of $_pages'),
              IconButton(onPressed: _page < _pages ? () { _page++; _load(); } : null, icon: const Icon(Icons.chevron_right)),
            ]),
        ]),
      ),
    );
  }
}
