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
    final done = await showModalBottomSheet<String>(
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expenses')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add expense'),
      ),
      body: Column(children: [
        if (_isAdmin)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(children: [
              Expanded(
                child: DropdownButtonFormField<int>(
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
                child: DropdownButtonFormField<int>(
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
        if (_error != null) Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)),
        if (!_loading && _error == null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: ListTile(
                leading: AccentIcon(Icons.account_balance_wallet, color: accentAt(2), size: 40),
                title: Text(_isAdmin ? 'Total for the term' : 'Current term: $_termName'),
                trailing: Text(naira(_total),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _rows.isEmpty
                  ? const Center(child: Text('No expenses recorded for this term.'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final r = _rows[i];
                        return Card(
                          child: ListTile(
                            leading: AccentIcon(Icons.receipt_long, color: accentAt(5), size: 40),
                            title: Text(r['description'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(r['date'].toString()),
                            trailing: Text(naira(r['amount'] as num), style: const TextStyle(fontWeight: FontWeight.w700)),
                            onTap: () => _edit(r),
                          ),
                        );
                      },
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
