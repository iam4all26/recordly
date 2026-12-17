import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'parent_sms_screens.dart';
import 'rk_kit.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// Last step before a bulk text goes out: the message, the cost, and everyone who will (or will not) get it.
/// Pops true once the text has been sent.
class SmsReviewScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> audience;
  final String message;
  final Map<String, dynamic> preview;
  const SmsReviewScreen({super.key, required this.audience, required this.message, required this.preview});

  @override
  ConsumerState<SmsReviewScreen> createState() => _SmsReviewScreenState();
}

class _SmsReviewScreenState extends ConsumerState<SmsReviewScreen> {
  late Map<String, dynamic> _p = widget.preview;
  final _search = TextEditingController();
  bool _busy = false;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _refresh() async {
    try {
      _p = Map<String, dynamic>.from(await _ctrl.authed('POST', 'sms/preview', body: {'audience': widget.audience, 'message': widget.message}) as Map);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _buy() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BuySmsScreen()));
    await _refresh();
  }

  Future<void> _send() async {
    final units = _n(_p['units']);
    final bal = _n(_p['balance_units']);
    if (units > bal) return _say('You need $units units but have $bal. Buy more units first.');
    final ok = await rkConfirm(context,
        title: 'Send SMS',
        text: 'Send this text to ${_p['recipients']} people? It will use about $units units. This cannot be undone.',
        action: 'Send now',
        icon: Icons.send_outlined);
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', 'sms/send', body: {'audience': widget.audience, 'message': widget.message}) as Map);
      if (!mounted) return;
      _say('${r['message'] ?? 'Sent.'}');
      Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
    } catch (_) {
      if (mounted) _say('Could not send. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _row(Map<String, dynamic> r, bool good) {
    final cs = Theme.of(context).colorScheme;
    final c = good ? Colors.green.shade600 : cs.error;
    return RkCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(children: [
        RkTile(good ? Icons.check_circle_outline : Icons.error_outline, color: c, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(good ? '${r['meta']}' : '${r['reason']}  |  ${r['meta']}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ),
        Text('${r['phone']}'.isEmpty ? '-' : '${r['phone']}', style: TextStyle(fontWeight: FontWeight.w700, color: c, fontSize: 12)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final q = _search.text.trim().toLowerCase();
    bool hit(Map<String, dynamic> r) => q.isEmpty || '${r['name']} ${r['phone']} ${r['meta']}'.toLowerCase().contains(q);
    final valid = _maps(_p['valid_list']).where(hit).toList();
    final bad = _maps(_p['invalid_list']).where(hit).toList();
    final units = _n(_p['units']);
    final bal = _n(_p['balance_units']);
    final short = units > bal;
    final left = bal - units;
    final recipients = _n(_p['recipients']).toInt();
    return Scaffold(
      body: Column(children: [
        const RkHeader('Review and send', subtitle: 'Check the message and who gets it'),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            RkCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const RkTile(Icons.sms_outlined, size: 38),
                  const SizedBox(width: 10),
                  Text('Message', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(14)),
                  child: Text(widget.message),
                ),
                const SizedBox(height: 8),
                Text('${widget.message.length} characters  |  ${_p['pages']} SMS page${_n(_p['pages']) == 1 ? '' : 's'} per person  |  sender: ${_p['sender_name'] ?? ''}',
                    style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
            Row(children: [
              Expanded(child: _stat('Recipients', '$recipients', cs.primary)),
              const SizedBox(width: 8),
              Expanded(child: _stat('Units needed', '$units', cs.onSurface)),
              const SizedBox(width: 8),
              Expanded(child: _stat('Balance', '$bal', short ? cs.error : Colors.green.shade600)),
            ]),
            const SizedBox(height: 10),
            if (short)
              RkCard(
                accent: cs.error,
                child: Row(children: [
                  RkTile(Icons.warning_amber_rounded, color: cs.error, size: 40),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Not enough units. You are short by ${units - bal}.', style: TextStyle(color: cs.error, fontWeight: FontWeight.w700))),
                  const SizedBox(width: 8),
                  FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(100, 40), maximumSize: const Size(130, 40)), onPressed: _buy, child: const Text('Buy units')),
                ]),
              )
            else
              RkInfo('Balance after sending: $left units', icon: Icons.account_balance_wallet_outlined),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: 'Search name or number', prefixIcon: Icon(Icons.search, color: cs.primary)),
            ),
            const SizedBox(height: 14),
            if (_maps(_p['invalid_list']).isNotEmpty) ...[
              RkSection('Cannot send (${_maps(_p['invalid_list']).length})'),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('These people have no usable number and will be skipped. Fix their numbers to include them.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ),
              for (final r in bad) _row(r, false),
              const SizedBox(height: 6),
            ],
            RkSection('Will receive (${_maps(_p['valid_list']).length})'),
            if (valid.isEmpty) const RkEmpty('No matching recipients.', icon: Icons.person_search_outlined),
            for (final r in valid) _row(r, true),
            const SizedBox(height: 12),
            RkButton(_busy ? 'Sending...' : 'Send to $recipients people', icon: Icons.send_outlined, busy: _busy, onPressed: recipients == 0 ? null : _send),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Back and edit')),
          ]),
        ),
      ]),
    );
  }

  Widget _stat(String label, String value, Color c) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        Text(value, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: c)),
        const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: t.labelSmall)),
      ]),
    );
  }
}
