import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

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

  Future<void> _post(String path, Map<String, dynamic> body) async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      _say('${d['message']}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Could not complete. Check your connection.');
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await _post('duty-roster/save', {
      'period': _period,
      'assignments': {for (final e in _roster.entries) if (e.value != null) '${e.key}': e.value},
    });
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _auto() async {
    final body = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AutoSheet(staff: _staff, period: _period ?? 1),
    );
    if (body != null) _post('duty-roster/auto', body);
  }

  Future<void> _manage() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TypesSheet(types: _types),
    );
    _load();
  }

  Future<void> _frequency() async {
    final f = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Roster frequency'), children: [
        for (final o in const ['daily', 'weekly', 'monthly'])
          SimpleDialogOption(onPressed: () => Navigator.pop(c, o), child: Text('${o[0].toUpperCase()}${o.substring(1)}${o == _freq ? '  (current)' : ''}')),
      ]),
    );
    if (f != null && f != _freq) {
      _period = null;
      _post('duty-roster/frequency', {'frequency': f});
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Duty roster'), actions: [
        PdfButton(path: 'duty-roster/pdf', query: () => {}, dialogTitle: 'Save duty roster'),
        if (_canAssign || _isAdmin)
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'auto') _auto();
              if (v == 'types') _manage();
              if (v == 'freq') _frequency();
            },
            itemBuilder: (_) => [
              if (_canAssign) const PopupMenuItem(value: 'auto', child: Text('Auto-assign')),
              if (_isAdmin) const PopupMenuItem(value: 'types', child: Text('Manage duties')),
              if (_isAdmin) const PopupMenuItem(value: 'freq', child: Text('Roster frequency')),
            ],
          ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _error == null) ...[
            Text('$_term  ·  ${_freq[0].toUpperCase()}${_freq.substring(1)} roster', style: t.bodySmall),
            const SizedBox(height: 8),
            PickField<int>(
              value: _period,
              decoration: const InputDecoration(labelText: 'Period'),
              items: [for (final p in _periods) DropdownMenuItem(value: _i(p['number']), child: Text('${p['label']}  (${p['range']})'))],
              onChanged: (v) {
                _period = v;
                _load();
              },
            ),
            const SizedBox(height: 12),
            if (_mine.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text('Your duty this period: ${_mine.join(', ')}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ),
            if (_types.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No duties have been set up yet.'))),
            for (final d in _types)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${d['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    if ('${d['description'] ?? ''}'.isNotEmpty) Text('${d['description']}', style: t.bodySmall),
                    const SizedBox(height: 8),
                    if (_canAssign)
                      PickField<int>(
                        value: _roster[_i(d['id'])],
                        decoration: const InputDecoration(labelText: 'Assigned to'),
                        items: [
                          const DropdownMenuItem(value: 0, child: Text('Nobody')),
                          for (final s in _staff) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}')),
                        ],
                        onChanged: (v) => setState(() => _roster[_i(d['id'])] = (v == null || v == 0) ? null : v),
                      )
                    else
                      Text(() {
                        final id = _roster[_i(d['id'])];
                        final m = _staff.where((s) => _i(s['id']) == id);
                        return m.isEmpty ? 'Not assigned' : '${m.first['name']}';
                      }(), style: t.bodyMedium),
                  ]),
                ),
              ),
            if (_canAssign && _types.isNotEmpty) ...[
              const SizedBox(height: 8),
              FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save roster')),
            ],
          ],
        ]),
      ),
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

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, scroll) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Auto-assign duties', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text('A fair random draw. Nobody gets two duties in one period. This replaces the roster of the periods it covers.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          PickField<String>(
            value: _scope,
            decoration: const InputDecoration(labelText: 'Cover'),
            items: const [
              DropdownMenuItem(value: 'this', child: Text('This period only')),
              DropdownMenuItem(value: 'remaining', child: Text('This period and all after it')),
              DropdownMenuItem(value: 'all', child: Text('Every period of the term')),
            ],
            onChanged: (v) => setState(() => _scope = v ?? 'this'),
          ),
          const SizedBox(height: 8),
          Text('Tap a name: once to skip, twice for light duty (picked less often).', style: Theme.of(context).textTheme.labelLarge),
          Expanded(
            child: ListView(controller: scroll, children: [
              for (final s in widget.staff)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${s['name']}'),
                  trailing: Text(_exclude.contains(_i(s['id'])) ? 'Skipped' : (_light.contains(_i(s['id'])) ? 'Light duty' : 'Normal')),
                  onTap: () => setState(() {
                    final id = _i(s['id']);
                    if (_exclude.contains(id)) {
                      _exclude.remove(id);
                      _light.add(id);
                    } else if (_light.contains(id)) {
                      _light.remove(id);
                    } else {
                      _exclude.add(id);
                    }
                  }),
                ),
            ]),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, {'scope': _scope, 'period': widget.period, 'exclude_staff': _exclude.toList(), 'light_duty_staff': _light.toList()}),
            child: const Text('Assign now'),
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
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Manage duties', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final d in _types)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${d['name']}'),
              subtitle: '${d['description'] ?? ''}'.isEmpty ? null : Text('${d['description']}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => setState(() {
                    _editing = _i(d['id']);
                    _name.text = '${d['name']}';
                    _desc.text = '${d['description'] ?? ''}';
                  }),
                ),
                IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _delete(d)),
              ]),
            ),
          const Divider(),
          Text(_editing == null ? 'Add a duty' : 'Edit duty', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Duty name')),
          const SizedBox(height: 10),
          TextField(controller: _desc, decoration: const InputDecoration(labelText: 'Description (optional)')),
          if (_error != null) ...[const SizedBox(height: 8), ErrorBox(_error!)],
          const SizedBox(height: 10),
          FilledButton(onPressed: _busy ? null : _save, child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_editing == null ? 'Add duty' : 'Save changes')),
        ]),
      ),
    );
  }
}
