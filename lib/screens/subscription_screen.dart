import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'campus_widgets.dart' show campusMsg;
import 'fees_screen.dart' show naira;
import 'payment_webview_screen.dart';
import 'rk_kit.dart';
import 'widgets.dart';

/// Renew or upgrade the school's plan and pay for it inside the app (website: admin/upgrade_plan.php). Admin only.
class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  Map<String, dynamic> _d = {};
  bool _loading = true, _busy = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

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
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'subscription/plans') as Map);
    } catch (e) {
      _error = campusMsg(e, 'Could not load the plans.');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  String _verb(String a) => a == 'renewal' ? 'Renew' : (a == 'upgrade' ? 'Upgrade to' : 'Subscribe to');

  Future<void> _pay(Map<String, dynamic> p) async {
    final ok = await rkConfirm(context,
        title: '${_verb('${p['action']}')} ${p['name']}?',
        text: 'You will pay ${naira((p['price'] as num).toDouble())} per ${'${p['period']}'.toLowerCase()} on the Paystack page. The plan starts as soon as the payment is confirmed.',
        action: 'Continue to payment',
        icon: Icons.payments_outlined);
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', 'subscription/pay', body: {'plan_slug': p['slug']}) as Map);
      final ref = '${r['reference']}';
      if (!mounted) return;
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => PaymentWebViewScreen(url: '${r['payment_url']}', title: 'Pay for ${p['name']}', doneMarker: 'rk_pay_done')),
      );
      // whatever happened on the payment page, the server decides by asking Paystack
      final v = Map<String, dynamic>.from(await _ctrl.authed('POST', 'subscription/pay/verify', body: {'reference': ref}) as Map);
      _say('${v['message'] ?? 'Done.'}');
      await _ctrl.checkSubscription();
      await _load();
    } catch (e) {
      _say(campusMsg(e, 'Could not confirm the payment. If money was taken, open this page again to check it.'));
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _plan(Map<String, dynamic> p) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final feats = ((p['features'] as List?) ?? const []).map((e) => '$e').toList();
    final current = p['current'] == true;
    return RkCard(
      margin: const EdgeInsets.only(bottom: 14),
      accent: p['premium'] == true ? Colors.purple : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${p['name']}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          if (current && _d['expired'] != true) RkPill('Active plan', cs.primary) else if (p['premium'] == true) RkPill('Best value', Colors.purple),
          const SizedBox(width: 6),
          RkPill('${p['period']}' == 'Year' ? 'Yearly' : 'Termly', cs.secondary),
        ]),
        const SizedBox(height: 6),
        Text.rich(TextSpan(children: [
          TextSpan(text: naira((p['price'] as num).toDouble()), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
          TextSpan(text: '  per ${'${p['period']}'.toLowerCase()}', style: t.bodySmall),
        ])),
        const SizedBox(height: 10),
        for (final f in feats)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.check_circle, size: 18, color: Colors.green.shade600),
              const SizedBox(width: 8),
              Expanded(child: Text(f, style: t.bodyMedium)),
            ]),
          ),
        const SizedBox(height: 10),
        RkButton('${_verb('${p['action']}')} ${p['name']}', icon: Icons.bolt, busy: _busy, onPressed: _busy ? null : () => _pay(p)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final expired = _d['expired'] == true;
    final label = '${_d['expires_label'] ?? ''}';
    final days = _d['days_left'];
    final plans = ((_d['plans'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    String status;
    if (expired) {
      status = label.isEmpty ? 'Your subscription is not active.' : 'Your subscription expired on $label. Choose a plan to restore access.';
    } else if (label.isEmpty) {
      status = 'Your subscription is active.';
    } else {
      status = 'Active until $label${days is num ? ' ($days days left)' : ''}.';
    }
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          const RkHeader('Subscription', subtitle: 'Renew or upgrade your school plan'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: _loading
                ? const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                : _error != null
                    ? ErrorBox(_error!)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        RkInfo(status, icon: expired ? Icons.warning_amber : Icons.verified_outlined),
                        const SizedBox(height: 14),
                        if (plans.isEmpty) const RkEmpty('No plans are available right now. Contact support.', icon: Icons.workspace_premium) else ...plans.map(_plan),
                        Text('Payments are secured by Paystack. Renewals and upgrades are applied as soon as the payment is confirmed.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      ]),
          ),
        ]),
      ),
    );
  }
}
