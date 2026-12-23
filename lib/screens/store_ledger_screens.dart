import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

Map<String, dynamic> _map(dynamic m) => Map<String, dynamic>.from(m as Map);

void _say(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

String _methodName(String m) => m == 'credit_student_account' ? 'On student account' : (m == 'transfer' ? 'Transfer' : 'Cash');

Widget _stat(BuildContext context, IconData icon, int accent, String value, String label) {
  final t = Theme.of(context).textTheme;
  return RkCard(
    margin: const EdgeInsets.only(bottom: 4),
    padding: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AccentIcon(icon, color: accentAt(accent), size: 34),
        const SizedBox(height: 8),
        FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        Text(label, style: t.bodySmall),
      ]),
    ),
  );
}

Widget _ldHeader(BuildContext context, String title, String subtitle) {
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
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
        ]),
      ),
    ),
  );
}

String _ldIni(String n) {
  final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
  return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
}

// ---------------------------------------------------------------------------------------------------------------
// Student ledger
// ---------------------------------------------------------------------------------------------------------------

/// Store credit, hostel, transport and library fines owed by students (the website's Student Ledger).
class StudentLedgerScreen extends ConsumerStatefulWidget {
  const StudentLedgerScreen({super.key});

  @override
  ConsumerState<StudentLedgerScreen> createState() => _StudentLedgerScreenState();
}

class _StudentLedgerScreenState extends ConsumerState<StudentLedgerScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _items = [];
  String _status = 'unpaid';
  int? _sessionId, _termId;
  num _total = 0;
  String _search = '';
  bool _loading = true;
  String? _error;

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
      final d = _map(await ref.read(appProvider.notifier).authed('GET', 'ledger',
          query: {'status': _status, if (_sessionId != null) 'session_id': _sessionId, if (_termId != null) 'term_id': _termId}));
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _items = _maps(d['items']);
      _total = (d['total_outstanding'] as num?) ?? 0;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> get _shown {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return _items;
    return _items.where((r) => '${r['student_name']} ${r['reg_number']} ${r['class_name']} ${r['type']} ${r['description']}'.toLowerCase().contains(q)).toList();
  }

  Future<void> _settle(Map<String, dynamic> r) async {
    String method = 'cash';
    final done = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Clear this debt', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('${r['student_name']}  |  ${r['type']}: ${r['description']}'),
            const SizedBox(height: 4),
            Text(naira(r['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 12),
            PickCard<String>(
              label: 'Paid by',
              icon: Icons.payments_outlined,
              value: method,
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('Cash')),
                DropdownMenuItem(value: 'transfer', child: Text('Transfer')),
                DropdownMenuItem(value: 'pos', child: Text('POS')),
              ],
              onChanged: (v) => setS(() => method = v ?? 'cash'),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Mark as paid'))),
            ]),
          ]),
        ),
      ),
    );
    if (done != true) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'ledger/settle',
          body: {'source_table': r['source_table'], 'source_id': r['source_id'], 'method': method});
      if (mounted) _say(context, 'Debt cleared and recorded in the audit log.');
      _load();
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final rows = _shown;
    final terms = _sessionId == null ? _terms : _terms.where((x) => x['session_id'] == _sessionId).toList();
    return Scaffold(
      body: Column(children: [
        _ldHeader(context, 'Student ledger', 'What students owe outside fees: store, hostel, transport, library.'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              PickCard<String>(
                label: 'Show',
                icon: Icons.filter_list,
                value: _status,
                items: const [
                  DropdownMenuItem(value: 'unpaid', child: Text('Unpaid debts')),
                  DropdownMenuItem(value: 'paid', child: Text('Paid or settled history')),
                  DropdownMenuItem(value: 'all', child: Text('Everything')),
                ],
                onChanged: (v) {
                  _status = v ?? 'unpaid';
                  _load();
                },
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: PickCard<int?>(
                    label: 'Session',
                    icon: Icons.event_note_outlined,
                    value: _sessionId,
                    hint: 'All sessions',
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('All sessions')),
                      for (final s in _sessions) DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}')),
                    ],
                    onChanged: (v) {
                      _sessionId = v;
                      _termId = null;
                      _load();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PickCard<int?>(
                    label: 'Term',
                    icon: Icons.calendar_view_week_outlined,
                    value: _termId,
                    hint: 'All terms',
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('All terms')),
                      for (final s in terms) DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}')),
                    ],
                    onChanged: (v) {
                      _termId = v;
                      _load();
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(labelText: 'Search student, class or type', prefixIcon: Icon(Icons.search)),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
              else ...[
                if (_status != 'paid')
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: cs.error.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      Icon(Icons.account_balance_wallet_outlined, color: cs.error, size: 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(naira(_total), style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: cs.error)),
                          ),
                          Text('Total outstanding (filtered)', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        ]),
                      ),
                    ]),
                  ),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(child: Text(_status == 'unpaid' ? 'No outstanding debts. All accounts are clear.' : 'No records for these filters.', textAlign: TextAlign.center)),
                  ),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: r['settleable'] == true ? () => _settle(r) : null,
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                          ),
                          child: Row(children: [
                            PersonAvatar(name: '${r['student_name']}', radius: 22, studentId: int.tryParse('${r['student_id']}')),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${r['student_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                                const SizedBox(height: 2),
                                Text('${r['class_name']}  ·  ${r['date']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                Text('${r['type']}: ${r['description']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                              ]),
                            ),
                            const SizedBox(width: 8),
                            Text(naira(r['amount'] as num), style: TextStyle(fontWeight: FontWeight.w800, color: _status == 'paid' ? Colors.green : cs.error)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                if (rows.any((r) => r['settleable'] == true))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Tap a store or library debt to mark it as paid.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------
// Store
// ---------------------------------------------------------------------------------------------------------------

class StoreScreen extends ConsumerStatefulWidget {
  const StoreScreen({super.key});

  @override
  ConsumerState<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends ConsumerState<StoreScreen> {
  int _tick = 0; // bumps after a sale or stock change so the other tabs reload

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        body: Column(children: [
          RkHeader('Store', subtitle: 'Sell items and track stock', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.storefront_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
          const TabBar(tabs: [Tab(text: 'Overview'), Tab(text: 'Sell'), Tab(text: 'Items'), Tab(text: 'Sales')]),
          Expanded(
            child: TabBarView(children: [
              _StoreOverview(key: ValueKey('o$_tick')),
              _StoreSell(key: ValueKey('s$_tick'), onChanged: () => setState(() => _tick++)),
              _StoreItems(key: ValueKey('i$_tick'), onChanged: () => setState(() => _tick++)),
              _StoreSales(key: ValueKey('h$_tick')),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _StoreOverview extends ConsumerStatefulWidget {
  const _StoreOverview({super.key});

  @override
  ConsumerState<_StoreOverview> createState() => _StoreOverviewState();
}

class _StoreOverviewState extends ConsumerState<_StoreOverview> {
  Map<String, dynamic> _d = {};
  bool _loading = true;
  String? _error;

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
      _d = _map(await ref.read(appProvider.notifier).authed('GET', 'store/summary'));
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        Row(children: [
          Expanded(child: _stat(context, Icons.payments, 0, naira((_d['today_sales'] as num?) ?? 0), "Today's takings")),
          const SizedBox(width: 10),
          Expanded(child: _stat(context, Icons.point_of_sale, 1, naira((_d['term_sales'] as num?) ?? 0), '${_d['term_name'] ?? 'This term'} takings')),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _stat(context, Icons.inventory_2, 2, '${_d['total_items'] ?? 0}', 'Items in store')),
          const SizedBox(width: 10),
          Expanded(child: _stat(context, Icons.warning_amber, 3, '${_d['low_stock'] ?? 0}', 'Low on stock')),
        ]),
        const SizedBox(height: 10),
        _stat(context, Icons.account_balance_wallet, 2, naira((_d['owed'] as num?) ?? 0), 'Owed by students (all terms)'),
        const SizedBox(height: 16),
        Text('Latest sales this term', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (_maps(_d['recent']).isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No sales yet this term.')),
        for (final s in _maps(_d['recent']))
          RkCard(
            margin: const EdgeInsets.only(bottom: 4),
            padding: EdgeInsets.zero,
            child: ListTile(
              title: Text('${s['buyer']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${s['ref']}  |  ${_methodName('${s['method']}')}  |  ${'${s['date']}'.split(' ').first}'),
              trailing: Text(naira(s['total'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
      ]),
    );
  }
}

class _StoreSell extends ConsumerStatefulWidget {
  final VoidCallback onChanged;
  const _StoreSell({super.key, required this.onChanged});

  @override
  ConsumerState<_StoreSell> createState() => _StoreSellState();
}

class _StoreSellState extends ConsumerState<_StoreSell> {
  List<Map<String, dynamic>> _items = [];
  final Map<int, int> _cart = {};
  final List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _found = [];
  final _buyer = TextEditingController();
  String _find = '', _q = '';
  String _customer = 'guest', _method = 'cash';
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _buyer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _items = _maps(_map(await ref.read(appProvider.notifier).authed('GET', 'store/items'))['items']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Map<String, dynamic>? _item(int id) {
    for (final i in _items) {
      if ((i['id'] as num).toInt() == id) return i;
    }
    return null;
  }

  num get _basket => _cart.entries.fold<num>(0, (s, e) => s + ((_item(e.key)?['selling_price'] as num? ?? 0) * e.value));

  void _add(Map<String, dynamic> i) {
    final id = (i['id'] as num).toInt();
    final stock = (i['quantity'] as num).toInt();
    final have = _cart[id] ?? 0;
    final targets = _customer == 'students' && _students.isNotEmpty ? _students.length : 1;
    if ((have + 1) * targets > stock) {
      _say(context, 'Only $stock of ${i['name']} in stock.');
      return;
    }
    setState(() => _cart[id] = have + 1);
  }

  void _remove(int id) {
    setState(() {
      final n = (_cart[id] ?? 0) - 1;
      if (n <= 0) {
        _cart.remove(id);
      } else {
        _cart[id] = n;
      }
    });
  }

  Future<void> _search() async {
    if (_find.trim().length < 2) return;
    try {
      final d = _map(await ref.read(appProvider.notifier).authed('GET', 'store/students', query: {'q': _find.trim()}));
      setState(() => _found = _maps(d['students']));
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not search. Check your connection.');
    }
  }

  Future<void> _sell() async {
    if (_cart.isEmpty) return;
    if (_customer == 'students' && _students.isEmpty) {
      _say(context, 'Choose at least one student.');
      return;
    }
    setState(() => _busy = true);
    try {
      final d = _map(await ref.read(appProvider.notifier).authed('POST', 'store/sell', body: {
        'items': [for (final e in _cart.entries) {'item_id': e.key, 'quantity': e.value}],
        'customer': _customer,
        'student_ids': [for (final s in _students) s['id']],
        'buyer_name': _buyer.text.trim(),
        'method': _method,
      }));
      final sales = _maps(d['sales']);
      if (mounted) {
        _say(context, 'Sale saved: ${sales.map((s) => s['ref']).join(', ')}');
        setState(() {
          _cart.clear();
          _students.clear();
          _found = [];
          _buyer.clear();
        });
        widget.onChanged();
      }
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    if (_loading) return const Center(child: CircularProgressIndicator());
    final shown = _items.where((i) => '${i['name']} ${i['sku']}'.toLowerCase().contains(_q.toLowerCase())).toList();
    final per = _customer == 'students' && _students.isNotEmpty ? _students.length : 1;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        if (_cart.isNotEmpty)
          Card(
            color: cs.primaryContainer.withValues(alpha: 0.35),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Basket', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                for (final e in _cart.entries)
                  Row(children: [
                    Expanded(child: Text('${_item(e.key)?['name'] ?? 'Item'}  x${e.value}')),
                    Text(naira(((_item(e.key)?['selling_price'] as num? ?? 0) * e.value))),
                    IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => _remove(e.key)),
                  ]),
                const Divider(),
                Text(per > 1 ? '${naira(_basket)} each, ${naira(_basket * per)} for $per students' : 'Total ${naira(_basket)}',
                    style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [ButtonSegment(value: 'guest', label: Text('Walk-in')), ButtonSegment(value: 'students', label: Text('Students'))],
                  selected: {_customer},
                  onSelectionChanged: (s) => setState(() {
                    _customer = s.first;
                    if (_customer == 'guest' && _method == 'credit_student_account') _method = 'cash';
                  }),
                ),
                const SizedBox(height: 10),
                if (_customer == 'guest')
                  TextField(controller: _buyer, decoration: const InputDecoration(labelText: 'Buyer name (optional)'))
                else ...[
                  if (_students.isNotEmpty)
                    Wrap(spacing: 6, children: [
                      for (final s in _students)
                        InputChip(label: Text('${s['name']}'), onDeleted: () => setState(() => _students.removeWhere((x) => x['id'] == s['id']))),
                    ]),
                  TextField(
                    decoration: InputDecoration(
                      labelText: 'Find student by name or reg number',
                      suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _search),
                    ),
                    textInputAction: TextInputAction.search,
                    onChanged: (v) => _find = v,
                    onSubmitted: (_) => _search(),
                  ),
                  for (final s in _found)
                    ListTile(
                      dense: true,
                      title: Text('${s['name']}'),
                      subtitle: Text('${s['class_name']}  ${s['reg_number']}'),
                      trailing: const Icon(Icons.add),
                      onTap: () => setState(() {
                        if (!_students.any((x) => x['id'] == s['id'])) _students.add(s);
                        _found = [];
                      }),
                    ),
                ],
                const SizedBox(height: 10),
                PickField<String>(
                  value: _method,
                  decoration: const InputDecoration(labelText: 'Payment'),
                  items: [
                    const DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    const DropdownMenuItem(value: 'transfer', child: Text('Transfer')),
                    if (_customer == 'students') const DropdownMenuItem(value: 'credit_student_account', child: Text('Add to student account (pay later)')),
                  ],
                  onChanged: (v) => setState(() => _method = v ?? 'cash'),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _sell,
                  child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Complete sale'),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 10),
        TextField(decoration: const InputDecoration(labelText: 'Search items', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => _q = v)),
        const SizedBox(height: 10),
        if (shown.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No items. Add some in the Items tab.'))),
        for (final i in shown)
          RkCard(
            margin: const EdgeInsets.only(bottom: 4),
            padding: EdgeInsets.zero,
            child: ListTile(
              title: Text('${i['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${naira(i['selling_price'] as num)}  |  ${i['quantity']} in stock', style: TextStyle(color: (i['quantity'] as num) <= 0 ? cs.error : null)),
              trailing: const Icon(Icons.add_shopping_cart),
              onTap: (i['quantity'] as num) <= 0 ? null : () => _add(i),
            ),
          ),
      ]),
    );
  }
}

class _StoreItems extends ConsumerStatefulWidget {
  final VoidCallback onChanged;
  const _StoreItems({super.key, required this.onChanged});

  @override
  ConsumerState<_StoreItems> createState() => _StoreItemsState();
}

class _StoreItemsState extends ConsumerState<_StoreItems> {
  List<Map<String, dynamic>> _items = [], _cats = [];
  bool _canDelete = false, _lowOnly = false, _loading = true;
  String _q = '';
  String? _error;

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
      final d = _map(await ref.read(appProvider.notifier).authed('GET', 'store/items'));
      _items = _maps(d['items']);
      _cats = _maps(d['categories']);
      _canDelete = d['can_delete'] == true;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _post(String path, Map<String, dynamic> body, String ok) async {
    try {
      await ref.read(appProvider.notifier).authed('POST', path, body: body);
      if (mounted) _say(context, ok);
      await _load();
      widget.onChanged();
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final name = TextEditingController(text: '${item?['name'] ?? ''}');
    final sku = TextEditingController(text: '${item?['sku'] ?? ''}');
    final qty = TextEditingController(text: item == null ? '' : '${item['quantity']}');
    final cost = TextEditingController(text: item == null ? '' : '${item['cost_price']}');
    final price = TextEditingController(text: item == null ? '' : '${item['selling_price']}');
    final alert = TextEditingController(text: item == null ? '10' : '${item['low_stock_alert']}');
    int? cat = (item?['category_id'] as num?)?.toInt();
    final go = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item == null ? 'Add item' : 'Edit item', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Item name')),
            const SizedBox(height: 10),
            PickField<int?>(
              value: cat,
              decoration: const InputDecoration(labelText: 'Category (optional)'),
              onClear: () => setS(() => cat = null),
              items: [for (final c in _cats) DropdownMenuItem<int?>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
              onChanged: (v) => setS(() => cat = v),
            ),
            const SizedBox(height: 10),
            TextField(controller: sku, decoration: const InputDecoration(labelText: 'Code (optional)')),
            const SizedBox(height: 10),
            TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity in stock')),
            const SizedBox(height: 10),
            TextField(controller: cost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Cost price')),
            const SizedBox(height: 10),
            TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Selling price')),
            const SizedBox(height: 10),
            TextField(controller: alert, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Warn me when stock is at or below')),
            const SizedBox(height: 14),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
            if (item != null && _canDelete) ...[
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Delete item')),
            ],
          ]),
        ),
      ),
    );
    final body = {
      if (item != null) 'id': item['id'],
      'name': name.text.trim(),
      'category_id': cat,
      'sku': sku.text.trim(),
      'quantity': int.tryParse(qty.text.trim()) ?? 0,
      'cost_price': double.tryParse(cost.text.trim()) ?? 0,
      'selling_price': double.tryParse(price.text.trim()) ?? 0,
      'low_stock_alert': int.tryParse(alert.text.trim()) ?? 10,
    };
    for (final c in [name, sku, qty, cost, price, alert]) {
      c.dispose();
    }
    if (go == 'save') {
      await _post('store/items/save', body, 'Item saved.');
    } else if (go == 'delete' && item != null && mounted) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete item?'),
          content: Text('Delete ${item['name']}? This cannot be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
          ],
        ),
      );
      if (yes == true) await _post('store/items/delete', {'id': item['id']}, 'Item deleted.');
    }
  }

  Future<void> _categories() async {
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Categories', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (_cats.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No categories yet.')),
            for (final c in _cats)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${c['name']}'),
                subtitle: Text('${c['items']} items'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    icon: const Icon(Icons.edit),
                    onPressed: () async {
                      final n = await _askName(ctx, 'Rename category', '${c['name']}');
                      if (n != null) {
                        await _post('store/categories/save', {'id': c['id'], 'name': n, 'description': c['description']}, 'Category saved.');
                        setS(() {});
                      }
                    },
                  ),
                  if (_canDelete)
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await _post('store/categories/delete', {'id': c['id']}, 'Category deleted.');
                        setS(() {});
                      },
                    ),
                ]),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                final n = await _askName(ctx, 'New category', '');
                if (n != null) {
                  await _post('store/categories/save', {'name': n}, 'Category added.');
                  setS(() {});
                }
              },
              child: const Text('Add category'),
            ),
          ]),
        ),
      ),
    );
  }

  Future<String?> _askName(BuildContext ctx, String title, String initial) async {
    final c = TextEditingController(text: initial);
    final r = await showDialog<String>(
      context: ctx,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    return (r == null || r.isEmpty) ? null : r;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_loading) return const Center(child: CircularProgressIndicator());
    final shown = _items.where((i) {
      if (_lowOnly && (i['quantity'] as num) > (i['low_stock_alert'] as num)) return false;
      return '${i['name']} ${i['sku']} ${i['category_name']}'.toLowerCase().contains(_q.toLowerCase());
    }).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        FilledButton(onPressed: () => _edit(), child: const Text('Add item')),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _categories, child: const Text('Manage categories')),
        const SizedBox(height: 12),
        TextField(decoration: const InputDecoration(labelText: 'Search items', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => _q = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Only items low on stock'), value: _lowOnly, onChanged: (v) => setState(() => _lowOnly = v)),
        if (shown.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No items to show.'))),
        for (final i in shown)
          RkCard(
            margin: const EdgeInsets.only(bottom: 4),
            padding: EdgeInsets.zero,
            child: ListTile(
              title: Text('${i['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([
                if ('${i['category_name']}'.isNotEmpty) '${i['category_name']}',
                'Cost ${naira(i['cost_price'] as num)}',
                'Price ${naira(i['selling_price'] as num)}',
              ].join('  |  ')),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${i['quantity']}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: (i['quantity'] as num) <= (i['low_stock_alert'] as num) ? cs.error : null)),
                Text('in stock', style: Theme.of(context).textTheme.bodySmall),
              ]),
              onTap: () => _edit(i),
            ),
          ),
      ]),
    );
  }
}

class _StoreSales extends ConsumerStatefulWidget {
  const _StoreSales({super.key});

  @override
  ConsumerState<_StoreSales> createState() => _StoreSalesState();
}

class _StoreSalesState extends ConsumerState<_StoreSales> {
  DateTime? _start; // null until the server tells us the term's range
  DateTime? _end;
  DateTime _from = DateTime(2020); // the term's first and last day (the date pickers stay inside it)
  DateTime _to = DateTime.now();
  List<Map<String, dynamic>> _sessions = [], _terms = [];
  int? _sid, _tid;
  bool _locked = true;
  String _termName = '';
  List<Map<String, dynamic>> _sales = [];
  num _total = 0, _collected = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _d(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = _map(await ref.read(appProvider.notifier).authed('GET', 'store/sales', query: {
        if (_sid != null) 'session_id': _sid,
        if (_tid != null) 'term_id': _tid,
        if (_start != null) 'start': _d(_start!),
        if (_end != null) 'end': _d(_end!),
      }));
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _sid = (d['session_id'] as num?)?.toInt();
      _tid = (d['term_id'] as num?)?.toInt();
      _locked = d['locked'] != false;
      _termName = '${d['term_name'] ?? ''}';
      _start = DateTime.tryParse('${d['start']}') ?? _start;
      _end = DateTime.tryParse('${d['end']}') ?? _end;
      _from = DateTime.tryParse('${d['range_start']}') ?? _from;
      _to = DateTime.tryParse('${d['range_end']}') ?? _to;
      _sales = _maps(d['sales']);
      _total = (d['total'] as num?) ?? 0;
      _collected = (d['collected'] as num?) ?? 0;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pick(bool start) async {
    final cur = (start ? _start : _end) ?? _from;
    final p = await showDatePicker(
      context: context,
      initialDate: cur.isBefore(_from) ? _from : (cur.isAfter(_to) ? _to : cur),
      firstDate: _from,
      lastDate: _to,
    );
    if (p == null) return;
    setState(() => start ? _start = p : _end = p);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
        if (_sessions.isNotEmpty && !_locked) ...[
          PeriodBar(
            sessions: _sessions,
            terms: _terms,
            sessionId: _sid,
            termId: _tid,
            onChanged: (s, t) {
              setState(() {
                _sid = s;
                _tid = t;
                _start = null;
                _end = null;
              });
              _load();
            },
          ),
          const SizedBox(height: 12),
        ] else if (_termName.isNotEmpty) ...[
          InfoChip('Showing $_termName, the current term.'),
          const SizedBox(height: 12),
        ],
        if (_start != null && _end != null)
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => _pick(true), child: Text('From ${_d(_start!)}'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: () => _pick(false), child: Text('To ${_d(_end!)}'))),
          ]),
        const SizedBox(height: 12),
        if (_error != null) ErrorBox(_error!),
        if (_loading)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else ...[
          Row(children: [
            Expanded(child: _stat(context, Icons.point_of_sale, 0, naira(_total), 'Sales value')),
            const SizedBox(width: 10),
            Expanded(child: _stat(context, Icons.payments, 1, naira(_collected), 'Collected')),
          ]),
          const SizedBox(height: 10),
          if (_sales.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No sales in this term.'))),
          for (final s in _sales)
            RkCard(
              margin: const EdgeInsets.only(bottom: 4),
              padding: EdgeInsets.zero,
              child: ExpansionTile(
                title: Text('${s['buyer']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${s['ref']}  |  ${'${s['date']}'.split(' ').first}  |  ${_methodName('${s['method']}')}'),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(naira(s['total'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                  if (s['status'] != 'paid') Text('Owing', style: TextStyle(color: cs.error, fontSize: 12)),
                ]),
                children: [
                  for (final l in _maps(s['lines']))
                    ListTile(dense: true, title: Text('${l['name']}  x${l['quantity']}'), trailing: Text(naira(l['subtotal'] as num))),
                  if ('${s['seller']}'.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Align(alignment: Alignment.centerLeft, child: Text('Sold by ${s['seller']}'))),
                ],
              ),
            ),
        ],
      ]),
    );
  }
}
