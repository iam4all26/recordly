import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Standard header: back tile, title, subtitle and a large faint icon.
Widget _rfHeader(BuildContext context, String title, String subtitle, IconData icon) {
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
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

/// Referral and rewards: the school's wallet, how others can name it when they sign up, coupons earned and referral history.
class ReferralScreen extends ConsumerStatefulWidget {
  const ReferralScreen({super.key});

  @override
  ConsumerState<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends ConsumerState<ReferralScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _d = {};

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
      _d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'referral') as Map);
    } on ApiException catch (e) {
      _error = e.isNetwork ? 'No connection. Check your internet and try again.' : e.message;
    } catch (_) {
      _error = 'Could not load. Please try again.';
    }
    if (mounted) setState(() => _loading = false);
  }

  String _naira(num v) {
    final s = v.toStringAsFixed(2);
    final parts = s.split('.');
    final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
    return '\u20A6$whole.${parts[1]}';
  }

  String _pct(num v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Copied: $text')));
  }

  BoxDecoration _box(ColorScheme cs) => BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      );

  Widget _copyRow(String label, String value, String hint) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: _box(cs),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
            const SizedBox(height: 2),
            Text(value.isEmpty ? '-' : value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cs.primary)),
            const SizedBox(height: 2),
            Text(hint, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
          ]),
        ),
        if (value.isNotEmpty) IconButton(onPressed: () => _copy(value), icon: const Icon(Icons.copy_outlined)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final coupons = ((_d['coupons'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final refs = ((_d['referrals'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final policy = '${_d['policy'] ?? ''}'.trim();
    return Scaffold(
      body: Column(children: [
        _rfHeader(context, 'Referral and rewards', 'Invite schools and earn rewards', Icons.card_giftcard),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ListView(padding: const EdgeInsets.all(16), children: [
                      ErrorBox(_error!),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
                    ])
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: _box(cs),
                          child: Row(children: [
                            ColorTile(Icons.account_balance_wallet_outlined, color: Colors.green.shade600, size: 46),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('WALLET BALANCE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
                                Text(_naira((_d['wallet_balance'] as num?) ?? 0), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                                Text('Can be used for SMS units or renewals.', style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                              ]),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 10),
                        _copyRow('Your referral name', '${_d['portal_name'] ?? ''}', 'Tell others to enter your portal name during signup.'),
                        _copyRow('Inviter phone number', '${_d['phone'] ?? ''}', 'They can also use your registered phone number.'),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [cs.primary, cs.primary.withValues(alpha: 0.75)]),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Row(children: [
                              Icon(Icons.card_giftcard, color: Colors.white),
                              SizedBox(width: 8),
                              Text('How it works', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                            ]),
                            const SizedBox(height: 10),
                            for (final t in [
                              'Share your portal name or phone number with school owners.',
                              'They enter your details in the referral box when they register.',
                              'You earn ${_pct((_d['cash_percent'] as num?) ?? 0)}% cash and a ${_pct((_d['discount_percent'] as num?) ?? 0)}% discount coupon once they pay.',
                            ].asMap().entries)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  CircleAvatar(radius: 10, backgroundColor: Colors.white24, child: Text('${t.key + 1}', style: const TextStyle(color: Colors.white, fontSize: 11))),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(t.value, style: const TextStyle(color: Colors.white, fontSize: 13))),
                                ]),
                              ),
                          ]),
                        ),
                        const SizedBox(height: 16),
                        Row(children: [
                          const Expanded(child: Text('Discount coupons', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                          Text('${coupons.length} available', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                        ]),
                        const SizedBox(height: 8),
                        if (coupons.isEmpty)
                          Container(padding: const EdgeInsets.all(18), decoration: _box(cs), child: const Center(child: Text('No active coupons yet. Refer a school to earn one!', textAlign: TextAlign.center)))
                        else
                          for (final c in coupons)
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                              decoration: _box(cs),
                              child: Row(children: [
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('${_pct((c['discount'] as num?) ?? 0)}% OFF', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.primary)),
                                    const SizedBox(height: 2),
                                    Text('${c['code']}', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
                                    if ('${c['expires']}'.isNotEmpty) Text('Expires ${c['expires']}', style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                                  ]),
                                ),
                                IconButton(onPressed: () => _copy('${c['code']}'), icon: const Icon(Icons.copy_outlined)),
                              ]),
                            ),
                        const SizedBox(height: 12),
                        const Text('Your referral history', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        if (refs.isEmpty)
                          Container(padding: const EdgeInsets.all(18), decoration: _box(cs), child: const Center(child: Text('No referrals yet. Share your code to start earning!', textAlign: TextAlign.center)))
                        else
                          for (final r in refs)
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(14),
                              decoration: _box(cs),
                              child: Row(children: [
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('${r['school']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                    Text('${r['date']}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                                  ]),
                                ),
                                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                  Text(_naira((r['cash'] as num?) ?? 0), style: TextStyle(fontWeight: FontWeight.w800, color: r['status'] == 'paid' ? Colors.green.shade700 : cs.onSurfaceVariant)),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: (r['status'] == 'paid' ? Colors.green : Colors.amber).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(r['status'] == 'paid' ? 'PAID' : 'PENDING',
                                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: r['status'] == 'paid' ? Colors.green.shade800 : Colors.amber.shade900)),
                                  ),
                                ]),
                              ]),
                            ),
                        if (policy.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: _box(cs),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('OFFICIAL POLICY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
                              const SizedBox(height: 8),
                              Text(policy, style: TextStyle(fontSize: 13, height: 1.45, color: cs.onSurfaceVariant)),
                            ]),
                          ),
                        ],
                      ]),
                    ),
        ),
      ]),
    );
  }
}
