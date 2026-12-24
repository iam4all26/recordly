import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'parent_pay.dart';
import 'rk_kit.dart' show RkHeader, RkCard, RkPill, RkTile, RkEmpty, RkInfo, RkSection, RkButton, rkConfirm;
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// Buy a result PIN (website result/purchase_pin.php): pay by card, or by bank transfer with a receipt the school approves.
/// Bought PINs stay listed here so a parent can find them again.
class ParentPinScreen extends ConsumerStatefulWidget {
  const ParentPinScreen({super.key});

  @override
  ConsumerState<ParentPinScreen> createState() => _ParentPinScreenState();
}

class _ParentPinScreenState extends ConsumerState<ParentPinScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  bool _busy = false;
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
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parent/pin') as Map);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  void _copy(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    _say('$label copied.');
  }

  Future<void> _buyByCard(Map t) async {
    if (_busy) return;
    final ok = await rkConfirm(context,
        title: 'Buy a result PIN?',
        text: '${t['term']} ${t['session']}: you will pay ${naira(_n(t['price']))} by card on the secure Paystack page. Your PIN appears here once the payment is confirmed.',
        action: 'Continue',
        icon: Icons.credit_card);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final r = await parentPayOnline(context, _ctrl,
        startPath: 'parent/pin/buy', body: {'session_id': _n(t['session_id']).toInt(), 'term_id': _n(t['term_id']).toInt()}, title: 'Pay with Paystack');
    if (r != null) {
      _say('${r['message']}');
      await _load();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _bankSheet(Map t) async {
    final bank = Map<String, dynamic>.from(_d!['bank'] as Map);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Pay by bank transfer', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('${t['term']} ${t['session']}  |  ${naira(_n(t['price']))}', style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 10),
          for (final e in [('Bank', '${bank['bank_name']}'), ('Account number', '${bank['account_number']}'), ('Account name', '${bank['account_name']}')])
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(e.$1, style: Theme.of(ctx).textTheme.labelSmall),
              subtitle: Text(e.$2, style: Theme.of(ctx).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              trailing: IconButton(icon: const Icon(Icons.copy, size: 20), onPressed: () => _copy(e.$1, e.$2)),
            ),
          const SizedBox(height: 8),
          Text('Transfer ${naira(_n(t['price']))}, then upload your receipt. The school checks it and your PIN appears on this page once approved.',
              style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _upload(t);
            },
            icon: const Icon(Icons.upload_file),
            label: const Text('Upload receipt'),
          ),
        ]),
      ),
    );
  }

  Future<void> _upload(Map t) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'], withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) {
      _say('That file could not be read. Try another one.');
      return;
    }
    if (bytes.length > 5 * 1024 * 1024) {
      _say('The file must be smaller than 5 MB.');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await _ctrl.authedUpload('parent/pin/bank',
          fileField: 'receipt', bytes: bytes, filename: f.name, fields: {'session_id': '${_n(t['session_id']).toInt()}', 'term_id': '${_n(t['term_id']).toInt()}'});
      _say(r is Map && r['message'] != null ? '${r['message']}' : 'Receipt uploaded.');
      await _load();
    } on ApiException catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Could not upload. Check your connection and try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final terms = (_d?['terms'] as List? ?? const []).whereType<Map>().toList();
    final mine = (_d?['mine'] as List? ?? const []).whereType<Map>().toList();
    final waiting = (_d?['waiting'] as List? ?? const []).whereType<Map>().toList();
    final card = _d?['card'] == true;
    final hasBank = _d?['bank'] is Map;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          const RkHeader('Result PIN', subtitle: 'Buy a PIN to open a result'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: _loading
                ? const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                : _error != null
                    ? ErrorBox(_error!)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (mine.isNotEmpty) ...[
                          const RkSection('My PINs'),
                          for (final p in mine)
                            RkCard(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Row(children: [
                                RkTile(Icons.pin, color: p['used'] == true ? cs.outline : Colors.green),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    SelectableText('${p['pin']}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                                    Text('${p['term']}  |  ${p['session']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                  ]),
                                ),
                                p['used'] == true ? RkPill('In use | ${p['uses_left']} left', cs.outline) : const RkPill('Not used yet', Colors.green),
                                IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy, size: 20), onPressed: () => _copy('PIN', '${p['pin']}')),
                              ]),
                            ),
                        ],
                        if (waiting.isNotEmpty) ...[
                          const RkSection('Waiting for the school'),
                          for (final w in waiting)
                            RkCard(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Row(children: [
                                RkTile(Icons.hourglass_top, color: accentAt(2)),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('${naira(_n(w['amount']))} receipt sent for checking', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                                    Text('Ref ${w['reference']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                  ]),
                                ),
                              ]),
                            ),
                        ],
                        const RkSection('Buy a PIN'),
                        if (!card && !hasBank)
                          const RkInfo('The school has not switched on PIN sales in the app yet. Please ask the school for a PIN.', icon: Icons.info_outline)
                        else if (terms.isEmpty)
                          const RkEmpty('The school has not set a PIN price for any term yet.', icon: Icons.pin)
                        else
                          for (final tm in terms)
                            RkCard(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(16),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Row(children: [
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('${tm['term']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                                      Text('${tm['session']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                    ]),
                                  ),
                                  Text(naira(_n(tm['price'])), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                                ]),
                                const SizedBox(height: 12),
                                if (tm['in_stock'] != true)
                                  const RkInfo('No PIN is available for this term right now. Please contact the school.', icon: Icons.info_outline)
                                else ...[
                                  if (card) RkButton('Pay by card', icon: Icons.credit_card, busy: _busy, onPressed: () => _buyByCard(tm)),
                                  if (card && hasBank) const SizedBox(height: 8),
                                  if (hasBank)
                                    OutlinedButton.icon(
                                      onPressed: _busy ? null : () => _bankSheet(tm),
                                      icon: const Icon(Icons.account_balance),
                                      label: const Text('Pay by bank transfer'),
                                    ),
                                ],
                              ]),
                            ),
                      ]),
          ),
        ]),
      ),
    );
  }
}
