import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart';
import 'sms_review_screen.dart';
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
  final bool showTabs;
  const _AudienceBox({super.key, required this.audience, required this.allowStudents, required this.classes, required this.staff, required this.roles, required this.onChanged, this.showTabs = true});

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

  /// A selector that looks like the other pickers but lets several items be ticked in a sheet.
  Widget _multi({required String label, required IconData icon, required String empty, required Map<Object, String> options, required Set selected}) {
    final names = [for (final e in options.entries) if (selected.contains(e.key)) e.value];
    return SelectorCard(
      label: label,
      icon: icon,
      hasValue: names.isNotEmpty,
      text: names.isEmpty ? empty : (names.length <= 2 ? names.join(', ') : '${names.length} selected'),
      onTap: () async {
        await showAppSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, setSheet) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text(label, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                    TextButton(
                      onPressed: () {
                        if (selected.length == options.length) {
                          selected.clear();
                        } else {
                          selected.addAll(options.keys);
                        }
                        setSheet(() {});
                        _changed();
                      },
                      child: Text(selected.length == options.length ? 'Clear all' : 'Select all'),
                    ),
                  ]),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.55),
                    child: ListView(shrinkWrap: true, children: [
                      for (final e in options.entries)
                        CheckboxListTile(
                          value: selected.contains(e.key),
                          title: Text(e.value),
                          onChanged: (v) {
                            v == true ? selected.add(e.key) : selected.remove(e.key);
                            setSheet(() {});
                            _changed();
                          },
                        ),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final groups = widget.allowStudents ? ['staff', 'student', 'parent'] : ['staff', 'parent'];
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.showTabs) ...[
        PickCard<String>(
          label: 'Who are you sending to',
          icon: Icons.people_alt_outlined,
          value: a.group,
          items: [
            for (final g in groups) DropdownMenuItem(value: g, child: Text(g == 'staff' ? 'Staff' : (g == 'student' ? 'Students' : 'Parents'))),
          ],
          onChanged: (g) {
            if (g == null || g == a.group) return;
            a.group = g;
            a.mode = 'all';
            a.roles.clear();
            a.classes.clear();
            a.ids.clear();
            _people = [];
            _filterClass = null;
            _changed();
          },
        ),
        const SizedBox(height: 10),
      ],
      PickCard<String>(
        label: 'Send to',
        icon: Icons.groups_outlined,
        value: a.mode,
        items: _modeItems,
        onChanged: (v) {
          a.mode = v ?? 'all';
          a.ids.clear();
          _changed();
        },
      ),
      if (a.mode == 'role') ...[
        const SizedBox(height: 10),
        _multi(
          label: 'Roles',
          icon: Icons.badge_outlined,
          empty: 'Choose roles',
          options: {for (final r in widget.roles) r: r},
          selected: a.roles,
        ),
      ],
      if (a.mode == 'class') ...[
        const SizedBox(height: 10),
        _multi(
          label: 'Classes',
          icon: Icons.class_outlined,
          empty: 'Choose classes',
          options: {for (final c in widget.classes) _i(c['id']): '${c['name']}'},
          selected: a.classes,
        ),
      ],
      if (a.mode == 'specific') ...[
        const SizedBox(height: 8),
        if (a.group != 'staff') ...[
          PickCard<int?>(
            label: 'Find in class',
            icon: Icons.class_outlined,
            value: _filterClass,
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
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
      await _load();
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

  int _tab = 0; // 0 All, 1 Parents, 2 Staff, 3 Others
  bool _searching = false;
  final _q = TextEditingController();
  static const _tabs = ['All', 'Parents', 'Staff', 'Others'];

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  int _group(Map<String, dynamic> a) {
    final x = '${a['audience']}'.toLowerCase();
    if (x.contains('parent')) return 1;
    if (x.contains('staff') || x.contains('teacher')) return 2;
    return 3;
  }

  List<Map<String, dynamic>> get _shown {
    final q = _q.text.trim().toLowerCase();
    return [
      for (final a in _items)
        if ((_tab == 0 || _group(a) == _tab) &&
            (q.isEmpty || '${a['title']}'.toLowerCase().contains(q) || '${a['message']}'.toLowerCase().contains(q)))
          a
    ];
  }

  Widget _anHeader(BuildContext context) {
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
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Announcements', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('View and manage announcements', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Icon(Icons.campaign_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            const SizedBox(width: 8),
          ]),
        ),
      ),
    );
  }

  Widget _tabBar(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
      child: Row(children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (var i = 0; i < _tabs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => setState(() => _tab = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                      decoration: BoxDecoration(
                        color: _tab == i ? cs.primary : cs.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _tab == i ? cs.primary : cs.outlineVariant),
                      ),
                      child: Text(_tabs[i],
                          style: TextStyle(fontWeight: FontWeight.w600, color: _tab == i ? cs.onPrimary : cs.onSurface)),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        IconButton(
          icon: Icon(_searching ? Icons.close : Icons.search),
          onPressed: () => setState(() {
            _searching = !_searching;
            if (!_searching) _q.clear();
          }),
        ),
      ]),
    );
  }

  Widget _card(Map<String, dynamic> a, ColorScheme cs, TextTheme t) {
    final c = _typeColor('${a['type']}');
    final isStaff = _group(a) == 2;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _busy ? null : () => _compose(a),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ColorTile(Icons.campaign_outlined, color: c, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${a['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Row(children: [
                    Icon(isStaff ? Icons.groups_outlined : Icons.people_outline, size: 15, color: cs.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text('${a['audience']}  \u2022  ${_day(a['created_at'])}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text('${a['message']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
                  const SizedBox(height: 8),
                  Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.menu_book_outlined, size: 15, color: cs.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text('${a['reads']} read', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ]),
                    if (a['must_read'] == true)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                        child: Text('Must read', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.primary)),
                      ),
                    if (a['expires_at'] != null)
                      Text('expires ${_day(a['expires_at'])}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                  const SizedBox(height: 6),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton.icon(
                      onPressed: _busy ? null : () => _compose(a),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit'),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _delete(a),
                      style: TextButton.styleFrom(foregroundColor: cs.error),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Delete'),
                    ),
                  ]),
                ]),
              ),
              Icon(Icons.chevron_right, color: cs.outline),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final shown = _shown;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _compose(), icon: const Icon(Icons.add), label: const Text('New')),
      body: Column(children: [
        _anHeader(context),
        _tabBar(cs),
        if (_searching)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _q,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: 'Search announcements', prefixIcon: Icon(Icons.search)),
            ),
          ),
        Expanded(
          child: SwipeTabs(
            index: _tab,
            count: _tabs.length,
            onChanged: (i) => setState(() => _tab = i),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 4, 16, 90), children: [
                if (_error != null) ErrorBox(_error!),
                if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                if (!_loading && shown.isEmpty && _error == null)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(child: Text(_items.isEmpty ? 'No announcements yet. Tap New to send one.' : 'No announcements here.')),
                  ),
                for (final a in shown) _card(a, cs, t),
              ]),
            ),
          ),
        ),
      ]),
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
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    Widget title(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(text, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        );
    return Scaffold(
      body: Column(children: [
        RkHeader(_editing ? 'Edit announcement' : 'New announcement',
            subtitle: _editing ? 'Change it and send it again' : 'Write a notice for your school',
            trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.campaign_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            )),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
            if (!_editing) ...[
              _AudienceBox(audience: _aud, allowStudents: true, classes: widget.classes, staff: widget.staff, roles: widget.roles, onChanged: () => setState(() {})),
              const SizedBox(height: 16),
            ] else
              RkCard(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.info_outline, size: 20, color: cs.primary),
                  const SizedBox(width: 10),
                  Expanded(child: Text('The audience cannot be changed. To reach different people, send a new announcement.', style: t.bodySmall)),
                ]),
              ),
            RkCard(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                title('Message'),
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
              ]),
            ),
            RkCard(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                title('Reading and expiry'),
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
              ]),
            ),
            RkCard(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                title('Action button (optional)'),
                TextField(controller: _btnText, decoration: const InputDecoration(labelText: 'Button text (optional)')),
                const SizedBox(height: 12),
                TextField(controller: _btnLink, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Button link (https://...)')),
              ]),
            ),
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _send, child: Text(_editing ? 'Update and resend' : 'Send announcement'))),
          ]),
        ),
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
    final sent = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => SmsReviewScreen(audience: _aud.toJson(), message: _msg.text.trim(), preview: p),
    ));
    if (sent == true && mounted) {
      setState(() {
        _msg.clear();
        _preview = null;
      });
    }
  }

  Widget _headerTabs(BuildContext context) {
    return CurvedHeader(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
      curve: 24,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(children: [
            Row(children: [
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
                  Text('Send bulk SMS', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                  Text('Send a text message to staff or parents in bulk.', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white70, fontSize: 12)),
                ]),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final len = _msg.text.length;
    final pages = len == 0 ? 0 : (len / 160).ceil();
    return Scaffold(
      body: Column(children: [
        _headerTabs(context),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 10)],
                  _AudienceBox(
                      audience: _aud,
                      allowStudents: false,
                      classes: _classes,
                      staff: _staff,
                      roles: _roles,
                      onChanged: () => setState(() => _preview = null)),
                  const SizedBox(height: 16),
                  Text('Message', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _msg,
                    minLines: 4,
                    maxLines: 8,
                    maxLength: 600,
                    onChanged: (_) => setState(() => _preview = null),
                    decoration: const InputDecoration(hintText: 'Type your message...', alignLabelWithHint: true),
                  ),
                  const SizedBox(height: 2),
                  RkFact(Icons.info_outline, '$len characters  |  $pages SMS page${pages == 1 ? '' : 's'} per person', color: cs.onSurfaceVariant),
                  const SizedBox(height: 14),
                  if (_preview != null)
                    RkCard(
                      accent: cs.primary,
                      child: Row(children: [
                        const RkTile(Icons.groups_outlined, size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${_preview!['recipients']} people will get this', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                            Text('About ${_preview!['units']} units  |  balance ${_preview!['balance_units']} units', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                            if (_i(_preview!['invalid']) > 0) Text('${_preview!['invalid']} skipped: no usable number', style: t.bodySmall?.copyWith(color: cs.error)),
                          ]),
                        ),
                      ]),
                    ),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                        onPressed: _busy ? null : _check,
                        icon: const Icon(Icons.paid_outlined, size: 20),
                        label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Check cost', maxLines: 1)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                        onPressed: _busy ? null : _send,
                        icon: const Icon(Icons.send_outlined, size: 20),
                        label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Review and send', maxLines: 1)),
                      ),
                    ),
                  ]),
                ]),
        ),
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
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
      showAppSheet<void>(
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
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        RkHeader(
          'SMS history',
          subtitle: 'Messages sent from the school',
          trailing: Material(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _invalid,
              child: const SizedBox(width: 44, height: 44, child: Icon(Icons.person_off_outlined, color: Colors.white)),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
              TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) { _page = 1; _load(); },
                decoration: InputDecoration(
                  labelText: 'Search messages',
                  prefixIcon: Icon(Icons.search, color: cs.primary),
                  suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: () { _page = 1; _load(); }),
                ),
              ),
              const SizedBox(height: 12),
              PickCard<String>(
                label: 'Sent to',
                icon: Icons.groups_outlined,
                value: _group,
                items: const [DropdownMenuItem(value: '', child: Text('Everyone')), DropdownMenuItem(value: 'staff', child: Text('Staff')), DropdownMenuItem(value: 'parent', child: Text('Parents'))],
                onChanged: (v) { setState(() => _group = v ?? ''); _page = 1; _load(); },
              ),
              const SizedBox(height: 12),
              RkInfo('$_total messages  |  ${_units.toStringAsFixed(0)} units used', icon: Icons.sms_outlined),
              const SizedBox(height: 12),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _logs.isEmpty && _error == null) const RkEmpty('No messages found.', icon: Icons.sms_outlined),
              for (final l in _logs)
                RkCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const RkTile(Icons.send_outlined, size: 38),
                      const SizedBox(width: 10),
                      Expanded(child: Text('${l['audience']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                      RkPill('${(l['units'] as num).toStringAsFixed(0)} units', cs.primary),
                    ]),
                    const SizedBox(height: 8),
                    Text('${l['message']}'),
                    const SizedBox(height: 8),
                    Wrap(spacing: 14, runSpacing: 4, children: [
                      RkFact(Icons.schedule, _day(l['sent_at'])),
                      RkFact(Icons.people_outline, '${l['recipients']} recipients'),
                      RkFact(Icons.person_outline, 'by ${l['sender']}'),
                    ]),
                  ]),
                ),
              if (_pages > 1)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(onPressed: _page > 1 ? () { _page--; _load(); } : null, icon: const Icon(Icons.chevron_left)),
                  Text('Page $_page of $_pages'),
                  IconButton(onPressed: _page < _pages ? () { _page++; _load(); } : null, icon: const Icon(Icons.chevron_right)),
                ]),
            ]),
          ),
        ),
      ]),
    );
  }
}
