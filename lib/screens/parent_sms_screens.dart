import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'payment_webview_screen.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

String _day(dynamic v) {
  final s = '${v ?? ''}';
  return s.length >= 16 ? s.substring(0, 16) : s;
}

String _money(num v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return 'NGN $b';
}

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

// ---------------------------------------------------------------- Parent messages

class ParentMessagesScreen extends ConsumerStatefulWidget {
  const ParentMessagesScreen({super.key});

  @override
  ConsumerState<ParentMessagesScreen> createState() => _ParentMessagesScreenState();
}

class _ParentMessagesScreenState extends ConsumerState<ParentMessagesScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parent-messages') as Map);
      _rows = _maps(d['conversations']);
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
    return Scaffold(
      appBar: AppBar(title: const Text('Parent messages')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No messages from parents yet.'))),
          for (final r in _rows)
            Card(
              child: ListTile(
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ParentThreadScreen(parentId: _i(r['parent_id']), name: '${r['name']}')));
                  _load();
                },
                title: Text('${r['name']}', style: t.titleSmall?.copyWith(fontWeight: _i(r['unread']) > 0 ? FontWeight.w800 : FontWeight.w600)),
                subtitle: Text('${r['last_message']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(_day(r['last_date']).replaceFirst(RegExp(r'^\d{4}-'), ''), style: t.bodySmall),
                  if (_i(r['unread']) > 0)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, borderRadius: BorderRadius.circular(10)),
                      child: Text('${r['unread']}', style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

class ParentThreadScreen extends ConsumerStatefulWidget {
  final int parentId;
  final String name;
  const ParentThreadScreen({super.key, required this.parentId, required this.name});

  @override
  ConsumerState<ParentThreadScreen> createState() => _ParentThreadScreenState();
}

class _ParentThreadScreenState extends ConsumerState<ParentThreadScreen> {
  List<Map<String, dynamic>> _msgs = [];
  final _reply = TextEditingController();
  final _scroll = ScrollController();
  bool _loading = true, _sending = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parent-messages/thread', query: {'parent_id': widget.parentId}) as Map);
      _msgs = _maps(d['messages']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) {
      setState(() => _loading = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _ctrl.authed('POST', 'parent-messages/reply', body: {'parent_id': widget.parentId, 'message': text});
      _reply.clear();
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not send. Check your connection.');
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: Column(children: [
        Expanded(
          child: ListView(controller: _scroll, padding: const EdgeInsets.all(16), children: [
            if (_error != null) ErrorBox(_error!),
            if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            for (final m in _msgs)
              Align(
                alignment: m['from_school'] == true ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: m['from_school'] == true ? cs.primaryContainer : cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if ('${m['subject']}'.isNotEmpty && m['from_school'] != true)
                      Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('${m['subject']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                    Text('${m['message']}'),
                    const SizedBox(height: 4),
                    Text(_day(m['created_at']), style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: _reply,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 5000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'Write a reply', counterText: ''),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- Buy SMS units

class BuySmsScreen extends ConsumerStatefulWidget {
  const BuySmsScreen({super.key});

  @override
  ConsumerState<BuySmsScreen> createState() => _BuySmsScreenState();
}

class _BuySmsScreenState extends ConsumerState<BuySmsScreen> with WidgetsBindingObserver {
  static const _prefKey = 'sms_pending_ref';
  num _balance = 0;
  List<Map<String, dynamic>> _bundles = [];
  List<Map<String, dynamic>> _pending = [];
  bool _ready = true, _loading = true, _busy = false, _waiting = false;
  String? _error, _ref;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the browser after paying: check the payment once.
    if (state == AppLifecycleState.resumed && _waiting && _ref != null && !_busy) {
      _waiting = false;
      _verify(_ref!);
    }
  }

  Future<void> _init() async {
    try {
      final p = await SharedPreferences.getInstance();
      _ref = p.getString(_prefKey);
    } catch (_) {}
    await _load();
  }

  Future<void> _remember(String? r) async {
    _ref = r;
    try {
      final p = await SharedPreferences.getInstance();
      if (r == null) {
        await p.remove(_prefKey);
      } else {
        await p.setString(_prefKey, r);
      }
    } catch (_) {}
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'sms/bundles') as Map);
      _balance = d['balance_units'] as num;
      _bundles = _maps(d['bundles']);
      _pending = _maps(d['pending']);
      _ready = d['payments_ready'] == true;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _buy(Map<String, dynamic> b) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'sms/buy', body: {'bundle_id': _i(b['id'])}) as Map);
      await _remember('${d['reference']}');
      if (!mounted) return;
      final back = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => PaymentWebViewScreen(url: '${d['authorization_url']}', title: 'Pay for SMS units'),
      ));
      if (mounted && _ref != null) {
        // Back from the payment page: check it once. A cancelled payment simply says it is not paid.
        if (back != null) await _verify(_ref!);
      }
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not start payment. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _verify(String reference) async {
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'sms/buy/verify', body: {'reference': reference}) as Map);
      await _remember(null);
      if (mounted) _say(context, '${d['message']}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (e.code == 'not_found') await _remember(null);
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not check the payment. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final refs = <String>{if (_ref != null) _ref!, for (final p in _pending) '${p['reference']}'};
    return Scaffold(
      appBar: AppBar(title: const Text('Buy SMS units')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            color: cs.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Your SMS balance', style: t.bodyMedium),
                Text('${_balance.toStringAsFixed(0)} units', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && !_ready) const ErrorBox('Online payment is not set up yet. Please contact support.'),
          if (refs.isNotEmpty) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Paid already?', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text('If you completed a payment and the units are not showing, check it here. Units are only added once.'),
                  const SizedBox(height: 8),
                  for (final r in refs)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [
                        Expanded(child: Text(r, style: t.bodySmall, overflow: TextOverflow.ellipsis)),
                        OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(120, 40)), onPressed: _busy ? null : () => _verify(r), child: const Text('Check payment')),
                      ]),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (!_loading && _bundles.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No SMS packs are available right now.'))),
          for (final b in _bundles)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${_i(b['units'])} units', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(_money(b['price'] as num), style: t.bodyMedium),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  // the app's buttons stretch to full width by default, so this one gets its own fixed size
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(96, 44), maximumSize: const Size(120, 44)),
                    onPressed: (_busy || !_ready) ? null : () => _buy(b),
                    child: const Text('Buy'),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          Text('You will pay on Paystack inside the app. When the payment finishes, it is checked automatically.', style: t.bodySmall),
        ]),
      ),
    );
  }
}
