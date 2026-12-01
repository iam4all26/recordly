import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Admin only: move students to a higher class (this session, or the next one at year end) and undo mistakes.
class PromoteStudentsScreen extends StatelessWidget {
  const PromoteStudentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Promote students'),
          bottom: const TabBar(tabs: [Tab(text: 'Promote'), Tab(text: 'History')]),
        ),
        body: const TabBarView(children: [_PromoteTab(), _HistoryTab()]),
      ),
    );
  }
}

class _PromoteTab extends ConsumerStatefulWidget {
  const _PromoteTab();

  @override
  ConsumerState<_PromoteTab> createState() => _PromoteTabState();
}

class _PromoteTabState extends ConsumerState<_PromoteTab> with AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>> _classes = [], _students = [];
  Map<String, dynamic>? _next;
  String _currentSession = '';
  int? _from, _to;
  String _mode = 'now';
  final Set<int> _picked = {};
  bool _booting = true, _loading = false, _busy = false;
  String? _error, _ok;

  @override
  bool get wantKeepAlive => true;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('promotion/setup') as Map);
      _classes = _maps(d['classes']);
      _currentSession = (d['current_session'] ?? '').toString();
      _next = d['next_session'] is Map ? Map<String, dynamic>.from(d['next_session'] as Map) : null;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _booting = false);
  }

  Future<void> _loadStudents() async {
    if (_from == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _picked.clear();
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'promotion/students', query: {'class_id': _from}) as Map);
      _students = _maps(d['students']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  String _className(int? id) => _classes.firstWhere((c) => c['id'] == id, orElse: () => {'name': '?'})['name'].toString();

  Future<void> _promote() async {
    if (_from == null || _to == null || _picked.isEmpty) {
      setState(() => _error = 'Choose the students and the class to promote them to.');
      return;
    }
    final target = _mode == 'rollover' ? 'the next session (${_next?['name']})' : 'the current session ($_currentSession)';
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Promote students?'),
        content: Text('${_picked.length} student(s) will move from ${_className(_from)} to ${_className(_to)} in $target.\n\nYou can undo this from the History tab.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Promote')),
        ],
      ),
    );
    if (go != true) return;
    setState(() {
      _busy = true;
      _error = null;
      _ok = null;
    });
    try {
      final d = await _ctrl.authed('POST', 'promotion/promote', body: {
        'from_class_id': _from,
        'to_class_id': _to,
        'mode': _mode,
        'student_ids': _picked.toList(),
      });
      _ok = (d is Map ? d['message'] : null)?.toString() ?? 'Done.';
      await _loadStudents();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs = Theme.of(context).colorScheme;
    if (_booting) return const Center(child: CircularProgressIndicator());
    final items = _classes.map((c) => DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))).toList();
    final canRoll = _next != null;
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (_error != null) ErrorBox(_error!),
      if (_ok != null)
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(12)),
          child: Text(_ok!, style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.w600)),
        ),
      Text('Current session: $_currentSession', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 10),
      SegmentedButton<String>(
        segments: [
          const ButtonSegment(value: 'now', label: Text('This session')),
          ButtonSegment(value: 'rollover', label: const Text('Next session'), enabled: canRoll),
        ],
        selected: {_mode},
        onSelectionChanged: (s) => setState(() => _mode = s.first),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 12),
        child: Text(
          canRoll
              ? (_mode == 'now' ? 'Mid-term move: the class changes in the current session.' : 'End of year: students join ${_next!['name']}.')
              : 'Next session is not created yet. Add it in School settings to enable end-of-year promotion.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      DropdownButtonFormField<int>(
        value: _from,
        decoration: const InputDecoration(labelText: 'Promote from'),
        items: items,
        onChanged: (v) {
          _from = v;
          _ok = null;
          _loadStudents();
        },
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<int>(
        value: _to,
        decoration: const InputDecoration(labelText: 'Promote to'),
        items: items,
        onChanged: (v) => setState(() => _to = v),
      ),
      const SizedBox(height: 12),
      if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      if (!_loading && _from != null && _students.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('No active students in this class.'))),
      if (!_loading && _students.isNotEmpty) ...[
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Select all (${_students.length})'),
          value: _picked.length == _students.length,
          onChanged: (v) => setState(() {
            _picked.clear();
            if (v == true) _picked.addAll(_students.map((s) => (s['id'] as num).toInt()));
          }),
        ),
        for (final s in _students)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${s['name']}'),
            subtitle: Text([if ('${s['reg_number']}'.isNotEmpty) '${s['reg_number']}', if (s['is_new_promotion'] == true) 'Promoted recently'].join('  |  ')),
            value: _picked.contains((s['id'] as num).toInt()),
            onChanged: (v) => setState(() {
              final id = (s['id'] as num).toInt();
              v == true ? _picked.add(id) : _picked.remove(id);
            }),
          ),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: _busy ? null : _promote,
            child: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text('Promote ${_picked.length} student(s)'),
          ),
        ),
      ],
    ]);
  }
}

class _HistoryTab extends ConsumerStatefulWidget {
  const _HistoryTab();

  @override
  ConsumerState<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends ConsumerState<_HistoryTab> {
  List<Map<String, dynamic>> _items = [];
  int _page = 1, _pages = 1;
  bool _loading = true;
  int? _busyId;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  Future<void> _load(int page) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'promotion/history', query: {'page': page}) as Map);
      _items = _maps(d['items']);
      _page = (d['page'] as num?)?.toInt() ?? page;
      _pages = (d['pages'] as num?)?.toInt() ?? 1;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _undo(Map<String, dynamic> r) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Undo this promotion?'),
        content: Text('${r['student_name']} goes back to ${r['from_class']}, and the record is removed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Undo')),
        ],
      ),
    );
    if (go != true) return;
    final id = (r['history_id'] as num).toInt();
    setState(() {
      _busyId = id;
      _error = null;
    });
    try {
      await _ctrl.authed('POST', 'promotion/revert', body: {'history_ids': [id]});
      await _load(_page);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busyId = null);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _items.isEmpty) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: () => _load(_page),
      child: ListView(padding: const EdgeInsets.all(12), children: [
        if (_error != null) ErrorBox(_error!),
        if (_items.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No promotions yet.'))),
        for (final r in _items)
          Card(
            child: ListTile(
              title: Text('${r['student_name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${r['from_class']} to ${r['to_class']}\n${r['session_name'] ?? ''}  |  ${r['promotion_date']}${r['admin_name'] != null ? '  |  ${r['admin_name']}' : ''}'),
              isThreeLine: true,
              trailing: _busyId == r['history_id']
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : TextButton(onPressed: _busyId != null ? null : () => _undo(r), child: const Text('Undo')),
            ),
          ),
        if (_pages > 1)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(onPressed: _page > 1 ? () => _load(_page - 1) : null, icon: const Icon(Icons.chevron_left)),
            Text('Page $_page of $_pages'),
            IconButton(onPressed: _page < _pages ? () => _load(_page + 1) : null, icon: const Icon(Icons.chevron_right)),
          ]),
      ]),
    );
  }
}
