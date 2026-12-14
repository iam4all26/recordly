import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Admin only: move students to a higher class (this session, or the next one at year end) and undo mistakes.
class PromoteStudentsScreen extends StatefulWidget {
  const PromoteStudentsScreen({super.key});

  @override
  State<PromoteStudentsScreen> createState() => _PromoteStudentsScreenState();
}

class _PromoteStudentsScreenState extends State<PromoteStudentsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Widget _tab(int i, IconData icon, String label) {
    final cs = Theme.of(context).colorScheme;
    final on = _tabs.index == i;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _tabs.animateTo(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: on ? cs.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 20, color: on ? cs.onPrimary : cs.onSurface),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontWeight: FontWeight.w800, color: on ? cs.onPrimary : cs.onSurface)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        CurvedHeader(
          padding: const EdgeInsets.fromLTRB(12, 0, 16, 26),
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
                    Text('Promote Students', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    Text('Move students to the next class / session', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.school_outlined, color: Colors.white),
                ),
              ]),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Row(children: [_tab(0, Icons.arrow_forward, 'Promote'), _tab(1, Icons.history, 'History')]),
        ),
        Expanded(child: TabBarView(controller: _tabs, children: const [_PromoteTab(), _HistoryTab()])),
      ]),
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

  Widget _selector(BuildContext context, IconData icon, Widget field) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(children: [
        ColorTile(icon, color: cs.primary, size: 34),
        const SizedBox(width: 8),
        Expanded(child: field),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs = Theme.of(context).colorScheme;
    if (_booting) return const Center(child: CircularProgressIndicator());
    const plain = InputBorder.none;
    final items = _classes.map((c) => DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}', overflow: TextOverflow.ellipsis))).toList();
    final canRoll = _next != null;
    final allPicked = _students.isNotEmpty && _picked.length == _students.length;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 10)],
          if (_ok != null)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Icon(Icons.check_circle_outline, color: Colors.green.shade700),
                const SizedBox(width: 10),
                Expanded(child: Text(_ok!, style: TextStyle(color: Colors.green.shade900, fontWeight: FontWeight.w600))),
              ]),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Icon(Icons.calendar_month_outlined, color: cs.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  const TextSpan(text: 'Current session: '),
                  TextSpan(text: _currentSession, style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
                ])),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
            child: Row(children: [
              for (final e in [('now', 'This Session', true), ('rollover', 'Next Session', canRoll)])
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: e.$3 ? () => setState(() => _mode = e.$1) : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: _mode == e.$1 ? cs.primary : Colors.transparent, borderRadius: BorderRadius.circular(11)),
                      child: Text(e.$2,
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: _mode == e.$1 ? cs.onPrimary : (e.$3 ? cs.onSurface : cs.onSurface.withValues(alpha: 0.35)))),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  canRoll
                      ? (_mode == 'now' ? 'Mid-term move: the class changes in the current session.' : 'End of year: students join ${_next!['name']}.')
                      : 'Next session is not created yet. Add it in School settings to enable end-of-year promotion.',
                  style: const TextStyle(height: 1.35),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: _selector(
                context,
                Icons.layers_outlined,
                PickField<int>(
                  value: _from,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Promote From *', border: plain, enabledBorder: plain, focusedBorder: plain, filled: false),
                  items: items,
                  onChanged: (v) {
                    _from = v;
                    _ok = null;
                    _loadStudents();
                  },
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _selector(
                context,
                Icons.layers_outlined,
                PickField<int>(
                  value: _to,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Promote To *', border: plain, enabledBorder: plain, focusedBorder: plain, filled: false),
                  items: items,
                  onChanged: (v) => setState(() => _to = v),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _from != null && _students.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('No active students in this class.'))),
          if (!_loading && _students.isNotEmpty) ...[
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => setState(() {
                _picked.clear();
                if (!allPicked) _picked.addAll(_students.map((s) => (s['id'] as num).toInt()));
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(children: [
                  Checkbox(
                    value: allPicked,
                    onChanged: (v) => setState(() {
                      _picked.clear();
                      if (v == true) _picked.addAll(_students.map((s) => (s['id'] as num).toInt()));
                    }),
                  ),
                  Text('Select All (${_students.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
            for (final s in _students)
              Builder(builder: (context) {
                final id = (s['id'] as num).toInt();
                final on = _picked.contains(id);
                final name = '${s['name']}'.trim();
                final parts = name.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
                final ini = parts.isEmpty ? '?' : (parts.length == 1 ? parts.first[0] : parts.first[0] + parts.last[0]).toUpperCase();
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: on ? cs.primary.withValues(alpha: 0.06) : cs.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: on ? cs.primary.withValues(alpha: 0.6) : cs.outlineVariant.withValues(alpha: 0.5)),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => setState(() => on ? _picked.remove(id) : _picked.add(id)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
                      child: Row(children: [
                        Checkbox(value: on, onChanged: (v) => setState(() => v == true ? _picked.add(id) : _picked.remove(id))),
                        Container(
                          width: 42,
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), shape: BoxShape.circle),
                          child: Text(ini, style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            Text(
                              [if ('${s['reg_number']}'.isNotEmpty) '${s['reg_number']}', if (s['is_new_promotion'] == true) 'Promoted recently'].join('  |  '),
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                );
              }),
          ],
        ]),
      ),
      if (!_loading && _students.isNotEmpty)
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          color: cs.surface,
          child: SafeArea(
            top: false,
            child: FilledButton.icon(
              onPressed: _busy ? null : _promote,
              icon: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.arrow_forward),
              label: Text('Promote ${_picked.length} Student(s)'),
            ),
          ),
        ),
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
  final _search = TextEditingController();
  String _session = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final q = _search.text.trim().toLowerCase();
    final sessions = {for (final r in _items) if ('${r['session_name'] ?? ''}'.isNotEmpty) '${r['session_name']}'}.toList()..sort();
    final shown = _items.where((r) {
      if (_session.isNotEmpty && '${r['session_name']}' != _session) return false;
      return q.isEmpty || '${r['student_name']}'.toLowerCase().contains(q);
    }).toList();
    return RefreshIndicator(
      onRefresh: () => _load(_page),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
        Row(children: [
          Expanded(
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search student...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_search.clear)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          PopupMenuButton<String>(
            tooltip: 'Filter by session',
            onSelected: (v) => setState(() => _session = v),
            itemBuilder: (_) => [
              CheckedPopupMenuItem(value: '', checked: _session.isEmpty, child: const Text('All sessions')),
              for (final x in sessions) CheckedPopupMenuItem(value: x, checked: _session == x, child: Text(x)),
            ],
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: _session.isEmpty ? cs.surface : cs.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: Icon(Icons.filter_alt_outlined, color: cs.primary),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 8)],
        if (shown.isEmpty && _error == null) Padding(padding: const EdgeInsets.all(32), child: Center(child: Text(_items.isEmpty ? 'No promotions yet.' : 'No promotion matches.'))),
        for (final r in shown)
          Builder(builder: (context) {
            final name = '${r['student_name']}'.trim();
            final parts = name.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
            final ini = parts.isEmpty ? '?' : (parts.length == 1 ? parts.first[0] : parts.first[0] + parts.last[0]).toUpperCase();
            Widget meta(IconData i, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(i, size: 15, color: cs.primary),
                  const SizedBox(width: 5),
                  Flexible(child: Text(t, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant), overflow: TextOverflow.ellipsis)),
                ]);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), shape: BoxShape.circle),
                  child: Text(ini, style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text('${r['from_class']}  \u2192  ${r['to_class']}', style: tt.bodyMedium),
                    const SizedBox(height: 4),
                    Wrap(spacing: 12, runSpacing: 2, children: [
                      meta(Icons.calendar_month_outlined, '${r['session_name'] ?? ''}'),
                      meta(Icons.event_outlined, '${r['promotion_date']}'),
                    ]),
                    if (r['admin_name'] != null) ...[const SizedBox(height: 2), meta(Icons.person_outline, '${r['admin_name']}')],
                  ]),
                ),
                const SizedBox(width: 8),
                _busyId == r['history_id']
                    ? const Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                    : FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                        onPressed: _busyId != null ? null : () => _undo(r),
                        icon: const Icon(Icons.undo, size: 18),
                        label: const Text('Undo'),
                      ),
              ]),
            );
          }),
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
