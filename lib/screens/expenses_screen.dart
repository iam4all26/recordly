import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _rows = [];
  int? _sessionId, _termId;
  bool _isAdmin = false;
  String _termName = '';
  num _total = 0;
  bool _loading = true;
  String? _error;
  final _search = TextEditingController();
  String _sort = 'newest';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _init();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  List<Map<String, dynamic>> get _termsOfSession => _terms.where((t) => t['session_id'] == _sessionId).toList();

  Future<void> _init() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'fees/options') as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _isAdmin = d['is_admin'] == true;
      _sessionId = (d['current_session_id'] as num?)?.toInt();
      _termId = (d['current_term_id'] as num?)?.toInt();
    } on ApiException catch (e) {
      _error = e.message;
      if (mounted) setState(() => _loading = false);
      return;
    }
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'expenses',
          query: {if (_termId != null) 'term_id': _termId}) as Map);
      final t = Map<String, dynamic>.from(d['term'] as Map);
      _termId = (t['id'] as num).toInt();
      _termName = t['name'].toString();
      _total = d['total'] as num;
      _rows = _maps(d['expenses']);
    } on ApiException catch (e) {
      _error = e.message;
      _rows = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    if (_termId == null) return;
    final done = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ExpenseSheet(termId: _termId!, row: row),
    );
    if (done != null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(done)));
      }
      await _load();
    }
  }

  Widget _header(BuildContext context) {
    return CurvedHeader(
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
                Text('Expenses', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                Text('Track and manage school expenses', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.bar_chart_rounded, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _stat(BuildContext context, IconData icon, Color color, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 6),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: color))),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }

  List<Map<String, dynamic>> get _shown {
    final q = _search.text.trim().toLowerCase();
    final l = _rows.where((r) => q.isEmpty || r['description'].toString().toLowerCase().contains(q)).toList();
    int cmpDate(Map<String, dynamic> a, Map<String, dynamic> b) => '${a['date']}'.compareTo('${b['date']}');
    switch (_sort) {
      case 'oldest':
        l.sort(cmpDate);
        break;
      case 'high':
        l.sort((a, b) => (b['amount'] as num).compareTo(a['amount'] as num));
        break;
      case 'low':
        l.sort((a, b) => (a['amount'] as num).compareTo(b['amount'] as num));
        break;
      default:
        l.sort((a, b) => cmpDate(b, a));
    }
    return l;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final nowMonth = ymd(DateTime.now()).substring(0, 7);
    num month = 0;
    for (final r in _rows) {
      if ('${r['date']}'.startsWith(nowMonth)) month += r['amount'] as num;
    }
    final shown = _shown;
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add Expense'),
      ),
      body: Column(children: [
        _header(context),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              if (_isAdmin)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(children: [
                    Expanded(
                      child: PickField<int>(
                        value: _sessionId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Session'),
                        items: [for (final s in _sessions) DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _sessionId = v;
                            final ts = _termsOfSession;
                            _termId = ts.isNotEmpty ? ts.first['id'] as int : null;
                          });
                          _load();
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PickField<int>(
                        value: _termsOfSession.any((t) => t['id'] == _termId) ? _termId : null,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Term'),
                        items: [for (final t in _termsOfSession) DropdownMenuItem(value: t['id'] as int, child: Text(t['name'].toString()))],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _termId = v);
                          _load();
                        },
                      ),
                    ),
                  ]),
                ),
              if (_error != null) ErrorBox(_error!),
              if (_loading)
                const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
              else if (_error == null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
                  ),
                  child: Row(children: [
                    ColorTile(Icons.account_balance_wallet_outlined, color: cs.primary, size: 46),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(_isAdmin ? 'Total for the term' : 'Current Term:\n$_termName', style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3)),
                    ),
                    Text(naira(_total), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: cs.primary)),
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  _stat(context, Icons.receipt_long, Colors.green.shade700, naira(_total), 'Total Expenses'),
                  const SizedBox(width: 10),
                  _stat(context, Icons.event_available_outlined, cs.primary, '${_rows.length}', 'Payments'),
                  const SizedBox(width: 10),
                  _stat(context, Icons.savings_outlined, Colors.amber.shade800, naira(month), 'This Month'),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search expenses...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _search.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_search.clear)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  PopupMenuButton<String>(
                    tooltip: 'Sort',
                    onSelected: (v) => setState(() => _sort = v),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'newest', child: Text('Newest first')),
                      PopupMenuItem(value: 'oldest', child: Text('Oldest first')),
                      PopupMenuItem(value: 'high', child: Text('Highest amount')),
                      PopupMenuItem(value: 'low', child: Text('Lowest amount')),
                    ],
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(color: cs.surface, shape: BoxShape.circle, border: Border.all(color: cs.outlineVariant)),
                      child: Icon(Icons.filter_list, color: cs.primary),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Center(child: Text(_rows.isEmpty ? 'No expenses recorded for this term.' : 'No expense matches your search.')),
                  )
                else
                  for (var i = 0; i < shown.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _edit(shown[i]),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                            child: Row(children: [
                              ColorTile(i.isEven ? Icons.shopping_basket_outlined : Icons.event_note_outlined, color: accentAt(i), size: 46),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(shown[i]['description'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                  const SizedBox(height: 2),
                                  Text(shown[i]['date'].toString(), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                ]),
                              ),
                              const SizedBox(width: 8),
                              Text(naira(shown[i]['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                              PopupMenuButton<String>(
                                onSelected: (_) => _edit(shown[i]),
                                itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Edit'))],
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
              ],
            ],
          ),
        ),
      ]),
    );
  }
}

class _ExpenseSheet extends ConsumerStatefulWidget {
  final int termId;
  final Map<String, dynamic>? row;
  const _ExpenseSheet({required this.termId, this.row});

  @override
  ConsumerState<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends ConsumerState<_ExpenseSheet> {
  late final TextEditingController _desc;
  late final TextEditingController _amount;
  final _reason = TextEditingController();
  late DateTime _date;
  bool _busy = false;
  String? _error;

  bool get _editing => widget.row != null;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    _desc = TextEditingController(text: r?['description']?.toString() ?? '');
    _amount = TextEditingController(
        text: r == null ? '' : (r['amount'] as num).toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), ''));
    _date = DateTime.tryParse(r?['date']?.toString() ?? '') ?? DateTime.now();
  }

  @override
  void dispose() {
    _desc.dispose();
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amt = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (_desc.text.trim().isEmpty) {
      setState(() => _error = 'Enter a description.');
      return;
    }
    if (amt == null || amt <= 0) {
      setState(() => _error = 'Enter an amount above zero.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', _editing ? 'expenses/edit' : 'expenses/add', body: {
        if (_editing) 'expense_id': widget.row!['id'] else 'term_id': widget.termId,
        'description': _desc.text.trim(),
        'amount': amt,
        'date': ymd(_date),
        if (_editing) 'reason': _reason.text.trim(),
      });
      if (!mounted) return;
      Navigator.pop(context, _editing ? 'Expense updated.' : 'Expense added.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(_editing ? 'Edit expense' : 'Add expense', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: _desc, enabled: !_busy, maxLength: 255, decoration: const InputDecoration(labelText: 'Description')),
          const SizedBox(height: 8),
          TextField(
            controller: _amount,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            decoration: const InputDecoration(labelText: 'Amount', prefixText: '\u20A6 '),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    final p = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                    );
                    if (p != null) setState(() => _date = p);
                  },
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: const Icon(Icons.event),
            label: Text('Date: ${ymd(_date)}'),
          ),
          if (_editing) ...[
            const SizedBox(height: 12),
            TextField(controller: _reason, enabled: !_busy, decoration: const InputDecoration(labelText: 'Reason for the change')),
          ],
          if (_error != null) ...[const SizedBox(height: 12), ErrorBox(_error!)],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(_editing ? 'Save changes' : 'Add expense'),
          ),
        ]),
      ),
    );
  }
}
