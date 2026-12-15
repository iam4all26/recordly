import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

const _dutyColors = [Color(0xFFD6457A), Color(0xFFF08A00), Color(0xFF12A150), Color(0xFF2F7DE1), Color(0xFF8B5CF6), Color(0xFF0EA5A5)];
const _dutyIcons = [Icons.groups_2_outlined, Icons.restaurant_outlined, Icons.schedule, Icons.checkroom_outlined, Icons.shield_outlined, Icons.cleaning_services_outlined];

Widget _sheetHead(BuildContext context, IconData icon, String title, String subtitle) {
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

/// Duty roster for the current term. Everyone on staff can look; admin and head teachers assign.
class DutyRosterScreen extends ConsumerStatefulWidget {
  const DutyRosterScreen({super.key});

  @override
  ConsumerState<DutyRosterScreen> createState() => _DutyRosterScreenState();
}

class _DutyRosterScreenState extends ConsumerState<DutyRosterScreen> {
  List<Map<String, dynamic>> _periods = [], _types = [], _staff = [];
  Map<int, int?> _roster = {};
  List<String> _mine = [];
  String _term = '', _freq = 'weekly';
  int? _period;
  bool _canAssign = false, _isAdmin = false, _loading = true, _saving = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'duty-roster', query: {if (_period != null) 'period': _period}) as Map);
      _periods = _maps(d['periods']);
      _types = _maps(d['duty_types']);
      _staff = _maps(d['staff']);
      _term = '${d['term']}';
      _freq = '${d['frequency']}';
      _period = _i(d['period']);
      _canAssign = d['can_assign'] == true;
      _isAdmin = d['is_admin'] == true;
      _mine = ((d['my_duties'] as List?) ?? const []).map((e) => '$e').toList();
      _roster = {for (final e in (Map<String, dynamic>.from(d['roster'] as Map)).entries) int.parse(e.key): _i(e.value)};
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<String?> _post(String path, Map<String, dynamic> body) async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      await _load(quiet: true);
      return '${d['message']}';
    } on ApiException catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Could not complete. Check your connection.');
    }
    return null;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final msg = await _post('duty-roster/save', {
      'period': _period,
      'assignments': {for (final e in _roster.entries) if (e.value != null) '${e.key}': e.value},
    });
    if (mounted) setState(() => _saving = false);
    if (msg != null && mounted) await _savedDialog(msg);
  }

  Future<void> _auto() async {
    final body = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AutoSheet(staff: _staff, period: _period ?? 1),
    );
    if (body != null) {
      final msg = await _post('duty-roster/auto', body);
      if (msg != null && mounted) await _savedDialog(msg);
    }
  }

  Future<void> _manage() async {
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TypesSheet(types: _types),
    );
    _load();
  }

  Future<void> _frequency() async {
    final f = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FrequencySheet(current: _freq),
    );
    if (f != null && f != _freq) {
      _period = null;
      final msg = await _post('duty-roster/frequency', {'frequency': f});
      if (msg != null) _say(msg);
    }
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
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Duty Roster', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Assign staff to duty days', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            if (_canAssign || _isAdmin)
              Container(
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                child: PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Colors.white),
                  onSelected: (v) {
                    if (v == 'auto') _auto();
                    if (v == 'types') _manage();
                    if (v == 'freq') _frequency();
                  },
                  itemBuilder: (_) => [
                    if (_canAssign) const PopupMenuItem(value: 'auto', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.auto_fix_high), title: Text('Auto-assign'))),
                    if (_isAdmin) const PopupMenuItem(value: 'types', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.layers_outlined), title: Text('Manage duties'))),
                    if (_isAdmin) const PopupMenuItem(value: 'freq', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.event_repeat_outlined), title: Text('Roster frequency'))),
                  ],
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _rosterCard(BuildContext context, Map<String, dynamic> d, int i) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final color = _dutyColors[i % _dutyColors.length];
    final icon = _dutyIcons[i % _dutyIcons.length];
    final desc = '${d['description'] ?? ''}';
    final id = _i(d['id']);
    Widget body;
    if (_canAssign) {
      body = PickCard<int>(
        label: '${d['name']}',
        icon: icon,
        hint: 'Nobody',
        value: _roster[id] ?? 0,
        items: [
          const DropdownMenuItem(value: 0, child: Text('Nobody')),
          for (final s in _staff) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}')),
        ],
        onChanged: (v) => setState(() => _roster[id] = (v == null || v == 0) ? null : v),
      );
    } else {
      final who = _staff.where((s) => _i(s['id']) == _roster[id]);
      body = Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
        child: Row(children: [
          ColorTile(icon, color: color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${d['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              Text(who.isEmpty ? 'Not assigned' : '${who.first['name']}', style: t.bodyMedium),
            ]),
          ),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        body,
        if (desc.isNotEmpty && _canAssign) Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 0), child: Text(desc, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant))),
      ]),
    );
  }

  Future<void> _savedDialog(String message) async {
    await showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: Color(0xFF12A150), shape: BoxShape.circle),
              child: const Icon(Icons.check, color: Colors.white, size: 38),
            ),
            const SizedBox(height: 14),
            Text('Roster Saved', style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: Theme.of(c).textTheme.bodyMedium),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _header(context),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _error == null) ...[
                Row(children: [
                  Expanded(child: Text('$_term  ·  ${_freq[0].toUpperCase()}${_freq.substring(1)} roster', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700))),
                  PdfButton(path: 'duty-roster/pdf', query: () => {}, dialogTitle: 'Save duty roster'),
                ]),
                const SizedBox(height: 4),
                PickCard<int>(
                  label: 'Period',
                  icon: Icons.calendar_month_outlined,
                  value: _period,
                  items: [for (final p in _periods) DropdownMenuItem(value: _i(p['number']), child: Text('${p['label']}  (${p['range']})'))],
                  onChanged: (v) {
                    _period = v;
                    _load();
                  },
                ),
                const SizedBox(height: 12),
                if (_mine.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      Icon(Icons.assignment_ind_outlined, color: cs.primary),
                      const SizedBox(width: 10),
                      Expanded(child: Text('Your duty this period: ${_mine.join(', ')}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                    ]),
                  ),
                if (_types.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No duties have been set up yet.'))),
                for (var i = 0; i < _types.length; i++) _rosterCard(context, _types[i], i),
                if (_canAssign && _types.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                    label: const Text('Save Roster'),
                  ),
                ],
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

class _FrequencySheet extends StatefulWidget {
  final String current;
  const _FrequencySheet({required this.current});

  @override
  State<_FrequencySheet> createState() => _FrequencySheetState();
}

class _FrequencySheetState extends State<_FrequencySheet> {
  late String _f = widget.current;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const opts = [
      ('daily', 'Daily', 'Assign duties for each day', Icons.today_outlined),
      ('weekly', 'Weekly', 'One roster for the whole week', Icons.date_range_outlined),
      ('monthly', 'Monthly', 'One roster for the whole month', Icons.calendar_month_outlined),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sheetHead(context, Icons.event_repeat_outlined, 'Roster Frequency', 'Set how often the roster repeats'),
        for (final o in opts)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() => _f = o.$1),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _f == o.$1 ? cs.primary.withValues(alpha: 0.08) : cs.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _f == o.$1 ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6), width: _f == o.$1 ? 1.5 : 1),
                ),
                child: Row(children: [
                  ColorTile(o.$4, color: cs.primary, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${o.$2}${o.$1 == widget.current ? ' (current)' : ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                      Text(o.$3, style: Theme.of(context).textTheme.bodySmall),
                    ]),
                  ),
                  Icon(_f == o.$1 ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: _f == o.$1 ? cs.primary : cs.outline),
                ]),
              ),
            ),
          ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.info_outline, color: cs.primary, size: 20),
            const SizedBox(width: 10),
            const Expanded(child: Text('This controls how often duties are assigned and repeated.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
          ]),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(onPressed: () => Navigator.pop(context, _f), icon: const Icon(Icons.check), label: const Text('Save Frequency')),
      ]),
    );
  }
}

class _AutoSheet extends StatefulWidget {
  final List<Map<String, dynamic>> staff;
  final int period;
  const _AutoSheet({required this.staff, required this.period});

  @override
  State<_AutoSheet> createState() => _AutoSheetState();
}

class _AutoSheetState extends State<_AutoSheet> {
  String _scope = 'this';
  final Set<int> _exclude = {}, _light = {};

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (_, scroll) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _sheetHead(context, Icons.auto_fix_high, 'Auto-Assign Duties', 'Automatically assign duties to staff'),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.auto_fix_high, color: cs.primary, size: 20),
              const SizedBox(width: 10),
              const Expanded(child: Text('A fair random draw. Nobody gets two duties in one period. This replaces the roster of the periods it covers.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
            ]),
          ),
          const SizedBox(height: 12),
          PickCard<String>(
            label: 'Cover',
            icon: Icons.calendar_month_outlined,
            value: _scope,
            items: const [
              DropdownMenuItem(value: 'this', child: Text('This period only')),
              DropdownMenuItem(value: 'remaining', child: Text('This period and all after it')),
              DropdownMenuItem(value: 'all', child: Text('Every period of the term')),
            ],
            onChanged: (v) => setState(() => _scope = v ?? 'this'),
          ),
          const SizedBox(height: 10),
          Text('Tap a name: once to skip, twice for light duty (picked less often).', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(controller: scroll, children: [
              for (final s in widget.staff)
                Builder(builder: (context) {
                  final id = _i(s['id']);
                  final skip = _exclude.contains(id);
                  final light = _light.contains(id);
                  final tone = skip ? Colors.red.shade600 : (light ? Colors.orange.shade800 : Colors.green.shade700);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => setState(() {
                        if (skip) {
                          _exclude.remove(id);
                          _light.add(id);
                        } else if (light) {
                          _light.remove(id);
                        } else {
                          _exclude.add(id);
                        }
                      }),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(children: [
                          CircleAvatar(
                            radius: 19,
                            backgroundColor: cs.primary.withValues(alpha: 0.12),
                            child: Text(_ini('${s['name']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 13)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: tone.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
                            child: Text(skip ? 'Skipped' : (light ? 'Light duty' : 'Normal'), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: tone)),
                          ),
                        ]),
                      ),
                    ),
                  );
                }),
            ]),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, {'scope': _scope, 'period': widget.period, 'exclude_staff': _exclude.toList(), 'light_duty_staff': _light.toList()}),
            icon: const Icon(Icons.auto_fix_high),
            label: const Text('Assign Now'),
          ),
        ]),
      ),
    );
  }
}

class _TypesSheet extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> types;
  const _TypesSheet({required this.types});

  @override
  ConsumerState<_TypesSheet> createState() => _TypesSheetState();
}

class _TypesSheetState extends ConsumerState<_TypesSheet> {
  late List<Map<String, dynamic>> _types = [...widget.types];
  final _name = TextEditingController();
  final _desc = TextEditingController();
  int? _editing;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'duty-roster/type', body: {if (_editing != null) 'id': _editing, 'name': _name.text.trim(), 'description': _desc.text.trim()});
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'duty-roster') as Map);
      _types = _maps(d['duty_types']);
      _name.clear();
      _desc.clear();
      _editing = null;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete(Map<String, dynamic> d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete duty?'),
        content: Text('Delete "${d['name']}" and everyone assigned to it?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'duty-roster/type/delete', body: {'ids': [_i(d['id'])]});
      _types.removeWhere((e) => e['id'] == d['id']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not delete. Check your connection.';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _sheetHead(context, Icons.layers_outlined, 'Manage Duties', 'Create and organise duty roles'),
          for (var i = 0; i < _types.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
              decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
              child: Row(children: [
                ColorTile(_dutyIcons[i % _dutyIcons.length], color: _dutyColors[i % _dutyColors.length], size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${_types[i]['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                    if ('${_types[i]['description'] ?? ''}'.isNotEmpty) Text('${_types[i]['description']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
                IconButton(
                  icon: Icon(Icons.edit_outlined, color: cs.primary),
                  onPressed: () => setState(() {
                    _editing = _i(_types[i]['id']);
                    _name.text = '${_types[i]['name']}';
                    _desc.text = '${_types[i]['description'] ?? ''}';
                  }),
                ),
                IconButton(icon: Icon(Icons.delete_outline, color: Colors.red.shade600), onPressed: () => _delete(_types[i])),
              ]),
            ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(_editing == null ? Icons.add : Icons.edit_outlined, color: cs.primary),
                const SizedBox(width: 8),
                Text(_editing == null ? 'Add a Duty' : 'Edit Duty', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if (_editing != null) ...[
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(() {
                      _editing = null;
                      _name.clear();
                      _desc.clear();
                    }),
                    child: const Text('Cancel'),
                  ),
                ],
              ]),
              const SizedBox(height: 10),
              TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Duty name *')),
              const SizedBox(height: 10),
              TextField(controller: _desc, decoration: const InputDecoration(labelText: 'Description (optional)')),
            ]),
          ),
          if (_error != null) ...[const SizedBox(height: 8), ErrorBox(_error!)],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(_editing == null ? Icons.add : Icons.check),
            label: Text(_editing == null ? 'Add Duty' : 'Save Changes'),
          ),
        ]),
      ),
    );
  }
}
