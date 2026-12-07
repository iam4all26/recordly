import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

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

String _day(dynamic v) {
  final s = '${v ?? ''}';
  return s.length >= 16 ? s.substring(0, 16) : s;
}

// ───────────────────────── Bank payments ─────────────────────────

class BankPaymentsScreen extends ConsumerStatefulWidget {
  const BankPaymentsScreen({super.key});

  @override
  ConsumerState<BankPaymentsScreen> createState() => _BankPaymentsScreenState();
}

class _BankPaymentsScreenState extends ConsumerState<BankPaymentsScreen> {
  static const _filters = {'pending': 'Pending', 'approved': 'Approved', 'rejected': 'Rejected', 'all': 'All'};
  String _status = 'pending';
  List<Map<String, dynamic>> _rows = [], _pins = [];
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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'bankpay', query: {'status': _status}) as Map);
      _rows = _maps(d['payments']);
      _pins = _maps(d['pins']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _receipt(Map<String, dynamic> p) {
    final url = '${p['receipt_url'] ?? ''}';
    if (url.isEmpty) return _say(context, 'No receipt was uploaded.');
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Receipt ${p['reference']}', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (p['receipt_is_pdf'] == true)
              SelectableText('This receipt is a PDF. Open this address in your browser:\n$url')
            else
              Flexible(
                child: InteractiveViewer(
                  child: Image.network(url,
                      errorBuilder: (_, __, ___) => const Padding(padding: EdgeInsets.all(16), child: Text('The receipt image could not be loaded.'))),
                ),
              ),
            Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))),
          ]),
        ),
      ),
    );
  }

  Future<void> _approve(Map<String, dynamic> p) async {
    if (_pins.isEmpty) return _say(context, 'There are no free PINs left. Generate PINs on the website first.');
    String? pin;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Approve payment'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${naira(p['amount'] as num)} from ${p['email']}'),
            const SizedBox(height: 12),
            PickField<String?>(
              value: pin,
              decoration: const InputDecoration(labelText: 'PIN to give'),
              items: _pins
                  .map((x) => DropdownMenuItem<String?>(
                      value: '${x['pin']}', child: Text('${x['pin']}  ·  ${x['session'] ?? ''} ${x['term'] ?? ''}'.trim())))
                  .toList(),
              onChanged: (v) => setD(() => pin = v),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: pin == null ? null : () => Navigator.pop(c, true), child: const Text('Approve')),
          ],
        ),
      ),
    );
    if (go != true || pin == null) return;
    await _act('bankpay/approve', {'id': p['id'], 'pin': pin});
  }

  Future<void> _reject(Map<String, dynamic> p) async {
    final ok = await _confirm(context, 'Reject payment', 'Reject ${p['reference']}? No PIN will be given to the parent.');
    if (!ok) return;
    await _act('bankpay/reject', {'id': p['id']});
  }

  Future<void> _act(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      if (mounted) _say(context, '${r['message'] ?? 'Done.'}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Bank payments')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          PickField<String>(
            value: _status,
            decoration: const InputDecoration(labelText: 'Show'),
            items: _filters.entries.map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value))).toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() => _status = v);
              _load();
            },
          ),
          const SizedBox(height: 6),
          Text('${_pins.length} free PIN(s) available', style: t.bodySmall),
          const SizedBox(height: 12),
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No bank payments here.'))),
          for (final p in _rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(naira(p['amount'] as num), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('${p['status']}'.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    ]),
                    Text('${p['email']}', style: t.bodyMedium),
                    Text('Ref ${p['reference']} · ${_day(p['created_at'])}', style: t.bodySmall),
                    if (p['status'] != 'pending' && p['approved_by'] != null) Text('By ${p['approved_by']}', style: t.bodySmall),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      OutlinedButton.icon(onPressed: () => _receipt(p), icon: const Icon(Icons.receipt_long, size: 18), label: const Text('Receipt')),
                      if (p['status'] == 'pending') ...[
                        FilledButton(onPressed: _busy ? null : () => _approve(p), child: const Text('Approve')),
                        TextButton(onPressed: _busy ? null : () => _reject(p), child: const Text('Reject')),
                      ],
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

// ───────────────────────── Result PIN fees ─────────────────────────

class PinFeesScreen extends ConsumerStatefulWidget {
  const PinFeesScreen({super.key});

  @override
  ConsumerState<PinFeesScreen> createState() => _PinFeesScreenState();
}

class _PinFeesScreenState extends ConsumerState<PinFeesScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _fees = [];
  int? _sessionId, _termId;
  final _amount = TextEditingController();
  bool _loading = true, _busy = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  List<Map<String, dynamic>> get _termsOfSession => _terms.where((t) => (t['session_id'] as num).toInt() == _sessionId).toList();

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    try {
      final o = Map<String, dynamic>.from(await _ctrl.cachedGet('fees/options') as Map);
      _sessions = _maps(o['sessions']);
      _terms = _maps(o['terms']);
      _sessionId = (o['current_session_id'] as num?)?.toInt() ?? (_sessions.isNotEmpty ? (_sessions.first['id'] as num).toInt() : null);
      _termId = (o['current_term_id'] as num?)?.toInt();
      if (!_termsOfSession.any((t) => (t['id'] as num).toInt() == _termId)) {
        _termId = _termsOfSession.isNotEmpty ? (_termsOfSession.first['id'] as num).toInt() : null;
      }
    } catch (_) {}
    await _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'pinfees') as Map);
      _fees = _maps(d['fees']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final amt = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (_sessionId == null || _termId == null) return _say(context, 'Choose a session and term.');
    if (amt == null || amt <= 0) return _say(context, 'Enter a valid fee amount.');
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', 'pinfees/save',
          body: {'session_id': _sessionId, 'term_id': _termId, 'fee_amount': amt}) as Map);
      if (mounted) _say(context, '${r['message'] ?? 'Saved.'}');
      _amount.clear();
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete(Map<String, dynamic> f) async {
    final ok = await _confirm(context, 'Delete PIN fee', 'Delete the PIN fee for ${f['session']} ${f['term']}? Parents will not be able to buy a PIN for that term.');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await _ctrl.authed('POST', 'pinfees/delete', body: {'id': f['id']});
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not delete. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Result PIN fees')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_error != null) ErrorBox(_error!),
          if (_sessions.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Set a PIN fee', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  PickField<int?>(
                    value: _sessionId,
                    decoration: const InputDecoration(labelText: 'Session'),
                    items: _sessions.map((s) => DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))).toList(),
                    onChanged: (v) => setState(() {
                      _sessionId = v;
                      final ts = _termsOfSession;
                      _termId = ts.isNotEmpty ? (ts.first['id'] as num).toInt() : null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  PickField<int?>(
                    value: _termId,
                    decoration: const InputDecoration(labelText: 'Term'),
                    items: _termsOfSession.map((s) => DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))).toList(),
                    onChanged: (v) => setState(() => _termId = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Fee amount (₦)'),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Save fee'))),
                ]),
              ),
            ),
          const SizedBox(height: 16),
          Text('Current fees', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _fees.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(16), child: Text('No PIN fees have been set yet.')),
          for (final f in _fees)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  title: Text('${f['session']} · ${f['term']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(naira(f['amount'] as num)),
                  trailing: IconButton(onPressed: _busy ? null : () => _delete(f), icon: const Icon(Icons.delete_outline)),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
