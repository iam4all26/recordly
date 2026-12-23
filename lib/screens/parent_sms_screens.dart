import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'payment_webview_screen.dart';
import 'rk_kit.dart';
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

Widget _pmHeader(BuildContext context, String title, String subtitle, IconData icon, {Widget? leading}) {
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
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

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
    final cs = Theme.of(context).colorScheme;
    final unread = _rows.fold<int>(0, (a, r) => a + _i(r['unread']));
    return Scaffold(
      body: Column(children: [
        _pmHeader(context, 'Parent messages', _loading ? 'Messages from parents' : (unread > 0 ? '$unread unread' : 'All caught up'), Icons.mail),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _rows.isEmpty && _error == null)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(children: [
                    Icon(Icons.mark_email_unread_outlined, size: 48, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                    const SizedBox(height: 10),
                    Text('No messages from parents yet.', style: TextStyle(color: cs.onSurfaceVariant)),
                  ]),
                ),
              for (final r in _rows)
                Builder(builder: (context) {
                  final n = _i(r['unread']);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: n > 0 ? cs.primary.withValues(alpha: 0.07) : cs.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: n > 0 ? cs.primary.withValues(alpha: 0.5) : cs.outlineVariant.withValues(alpha: 0.6)),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ParentThreadScreen(parentId: _i(r['parent_id']), name: '${r['name']}')));
                        _load();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          PersonAvatar(name: '${r['name']}', radius: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${r['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: n > 0 ? FontWeight.w800 : FontWeight.w700)),
                              const SizedBox(height: 3),
                              Text('${r['last_message']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, fontWeight: n > 0 ? FontWeight.w600 : FontWeight.w400)),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(_day(r['last_date']).replaceFirst(RegExp(r'^\d{4}-'), ''), style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                            if (n > 0)
                              Container(
                                margin: const EdgeInsets.only(top: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(12)),
                                child: Text('$n', style: TextStyle(color: cs.onPrimary, fontSize: 12, fontWeight: FontWeight.w800)),
                              ),
                          ]),
                        ]),
                      ),
                    ),
                  );
                }),
            ]),
          ),
        ),
      ]),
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
      body: Column(children: [
        _pmHeader(context, widget.name, 'Conversation with parent', Icons.forum),
        Expanded(
          child: ListView(controller: _scroll, padding: const EdgeInsets.all(16), children: [
            if (_error != null) ErrorBox(_error!),
            if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            for (final m in _msgs)
              Builder(builder: (context) {
                final mine = m['from_school'] == true;
                return Align(
                  alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                    decoration: BoxDecoration(
                      color: mine ? cs.primary : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(20),
                        topRight: const Radius.circular(20),
                        bottomLeft: Radius.circular(mine ? 20 : 4),
                        bottomRight: Radius.circular(mine ? 4 : 20),
                      ),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if ('${m['subject']}'.isNotEmpty && !mine)
                        Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('${m['subject']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                      Text('${m['message']}', style: TextStyle(height: 1.3, color: mine ? cs.onPrimary : cs.onSurface)),
                      const SizedBox(height: 4),
                      Text(_day(m['created_at']), style: TextStyle(fontSize: 10.5, color: (mine ? cs.onPrimary : cs.onSurfaceVariant).withValues(alpha: 0.75))),
                    ]),
                  ),
                );
              }),
          ]),
        ),
        Container(
          decoration: BoxDecoration(color: cs.surface, border: Border(top: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)))),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: TextField(
                    controller: _reply,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: 5000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Write a reply',
                      counterText: '',
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                    ),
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
      body: Column(children: [
        const RkHeader('Buy SMS units', subtitle: 'Top up your SMS balance to keep sending messages.'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: brandGradient(cs), borderRadius: BorderRadius.circular(22)),
                child: Row(children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(18)),
                    child: const Icon(Icons.sms_outlined, color: Colors.white, size: 30),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Your SMS balance', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                      Text('${_balance.toStringAsFixed(0)} units', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  Icon(Icons.chat_bubble_outline, size: 52, color: Colors.white.withValues(alpha: 0.25)),
                ]),
              ),
              const SizedBox(height: 14),
              if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 10)],
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && !_ready) ...[const ErrorBox('Online payment is not set up yet. Please contact support.'), const SizedBox(height: 10)],
              if (refs.isNotEmpty)
                RkCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const RkTile(Icons.verified_outlined, size: 40),
                      const SizedBox(width: 10),
                      Expanded(child: Text('Paid already?', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                    ]),
                    const SizedBox(height: 8),
                    Text('If you completed a payment and the units are not showing, check it here. Units are only added once.',
                        style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    for (final r in refs)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(14)),
                              child: Text(r, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(120, 44), maximumSize: const Size(150, 44)),
                            onPressed: _busy ? null : () => _verify(r),
                            child: const Text('Check payment', maxLines: 1),
                          ),
                        ]),
                      ),
                  ]),
                ),
              const RkSection('Choose a package'),
              if (!_loading && _bundles.isEmpty && _error == null) const RkEmpty('No SMS packs are available right now.', icon: Icons.sms_outlined),
              if (_bundles.isNotEmpty)
                RkCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var n = 0; n < _bundles.length; n++) ...[
                      if (n > 0) Divider(height: 1, indent: 14, endIndent: 14, color: cs.outlineVariant.withValues(alpha: 0.5)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                        child: Row(children: [
                          const RkTile(Icons.layers_outlined, size: 42),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${_i(_bundles[n]['units'])} units', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                              Text(_money(_bundles[n]['price'] as num), style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                            ]),
                          ),
                          // the app's buttons stretch to full width by default, so this one gets its own fixed size
                          FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(88, 42), maximumSize: const Size(110, 42)),
                            onPressed: (_busy || !_ready) ? null : () => _buy(_bundles[n]),
                            child: const Text('Buy'),
                          ),
                        ]),
                      ),
                    ],
                  ]),
                ),
              const SizedBox(height: 4),
              const RkInfo('You will pay on Paystack inside the app. When the payment finishes, it is checked automatically.', icon: Icons.lock_outline),
            ]),
          ),
        ),
      ]),
    );
  }
}
