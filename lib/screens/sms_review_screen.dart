import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'parent_sms_screens.dart';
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Send SMS'),
        content: Text('Send this text to ${_p['recipients']} people? It will use about $units units. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Send now')),
        ],
      ),
    );
    if (ok != true) return;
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
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(good ? Icons.check_circle : Icons.error, color: good ? Colors.green.shade600 : cs.error, size: 22),
      title: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(good ? '${r['meta']}' : '${r['reason']}  |  ${r['meta']}'),
      trailing: Text('${r['phone']}'.isEmpty ? '-' : '${r['phone']}', style: TextStyle(fontWeight: FontWeight.w700, color: good ? Colors.green.shade600 : cs.error)),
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
      appBar: AppBar(title: const Text('Review and send')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('MESSAGE', style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
          child: Text(widget.message),
        ),
        const SizedBox(height: 4),
        Text('${widget.message.length} characters  |  ${_p['pages']} SMS page${_n(_p['pages']) == 1 ? '' : 's'} per person  |  sender: ${_p['sender_name'] ?? ''}', style: t.bodySmall),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _stat('Recipients', '$recipients', cs.primary)),
          const SizedBox(width: 8),
          Expanded(child: _stat('Units needed', '$units', cs.onSurface)),
          const SizedBox(width: 8),
          Expanded(child: _stat('Balance', '$bal', short ? cs.error : Colors.green.shade600)),
        ]),
        const SizedBox(height: 8),
        if (short)
          Card(
            color: cs.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: Text('Not enough units. You are short by ${units - bal}.', style: TextStyle(color: cs.onErrorContainer, fontWeight: FontWeight.w700))),
                const SizedBox(width: 8),
                FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(110, 40), maximumSize: const Size(140, 40)), onPressed: _buy, child: const Text('Buy units')),
              ]),
            ),
          )
        else
          Text('Balance after sending: $left units', style: t.bodySmall),
        const SizedBox(height: 14),
        TextField(controller: _search, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Search name or number', prefixIcon: Icon(Icons.search))),
        const SizedBox(height: 12),
        if (_maps(_p['invalid_list']).isNotEmpty) ...[
          Text('CANNOT SEND (${_maps(_p['invalid_list']).length})', style: t.labelMedium?.copyWith(color: cs.error, fontWeight: FontWeight.w800)),
          const Text('These people have no usable number and will be skipped. Fix their numbers to include them.'),
          for (final r in bad) _row(r, false),
          const Divider(),
        ],
        Text('WILL RECEIVE (${_maps(_p['valid_list']).length})', style: t.labelMedium?.copyWith(color: Colors.green.shade600, fontWeight: FontWeight.w800)),
        if (valid.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('No matching recipients.')),
        for (final r in valid) _row(r, true),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: (_busy || recipients == 0) ? null : _send,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
          label: Text(_busy ? 'Sending...' : 'Send to $recipients people'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Back and edit')),
      ]),
    );
  }

  Widget _stat(String label, String value, Color c) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        child: Column(children: [
          Text(value, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: c)),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: t.labelSmall)),
        ]),
      ),
    );
  }
}
