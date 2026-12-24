import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'parent_home.dart' show parentChildrenProvider;
import 'parent_pay.dart';
import 'parent_payments_screen.dart';
import 'rk_kit.dart' show RkHeader, RkCard, RkPill, RkTile, RkButton, RkInfo, RkSection, rkConfirm;
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// One child's fee for this term, the school's bank details, and proof-of-payment upload (website parent/pay_fees.php).
class ParentFeesScreen extends ConsumerStatefulWidget {
  final int studentId;
  final String name;
  const ParentFeesScreen({super.key, required this.studentId, required this.name});

  @override
  ConsumerState<ParentFeesScreen> createState() => _ParentFeesScreenState();
}

class _ParentFeesScreenState extends ConsumerState<ParentFeesScreen> {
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
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parent/fees', query: {'student_id': '${widget.studentId}'}) as Map);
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

  Future<void> _upload(double balance) async {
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
    if (!mounted) return;
    final ok = await rkConfirm(context,
        title: 'Send proof of payment?',
        text: 'You are telling the school you have paid ${naira(balance)} for ${widget.name}. The school will check it and confirm.',
        action: 'Send',
        icon: Icons.upload_file);
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final r = await _ctrl.authedUpload('parent/pay/proof',
          fileField: 'receipt', bytes: bytes, filename: f.name, fields: {'student_id': '${widget.studentId}'});
      _say(r is Map && r['message'] != null ? '${r['message']}' : 'Receipt uploaded.');
      ref.invalidate(parentChildrenProvider);
      await _load();
    } on ApiException catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Could not upload. Check your connection and try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _payOnline(String gateway, String label, double balance) async {
    if (_busy) return;
    final ok = await rkConfirm(context,
        title: 'Pay with $label?',
        text: 'You will pay ${naira(balance)}, the full balance for ${widget.name}, on the secure $label page. The fee is recorded when the payment is confirmed.',
        action: 'Continue',
        icon: Icons.credit_card);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final r = await parentPayOnline(context, _ctrl, startPath: 'parent/pay/start', body: {'student_id': widget.studentId, 'gateway': gateway}, title: 'Pay with $label');
    if (r != null) {
      _say('${r['message']}  Receipt number ${r['receipt_number']}.');
      ref.invalidate(parentChildrenProvider);
      await _load();
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _copyRow(BuildContext context, String label, String value) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
            Text(value, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          ]),
        ),
        IconButton(
          tooltip: 'Copy',
          icon: const Icon(Icons.copy, size: 20),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: value));
            _say('$label copied.');
          },
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    Widget body;
    if (_loading) {
      body = const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()));
    } else if (_error != null) {
      body = Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!));
    } else {
      final d = _d!;
      final child = Map<String, dynamic>.from(d['child'] as Map);
      final fee = Map<String, dynamic>.from(child['fee'] as Map);
      final total = _n(fee['total']).toDouble();
      final paid = _n(fee['paid']).toDouble();
      final balance = _n(fee['balance']).toDouble();
      final bank = d['bank'] is Map ? Map<String, dynamic>.from(d['bank'] as Map) : null;
      final gateways = (d['gateways'] as List? ?? const []).whereType<Map>().toList();
      final waiting = (d['waiting'] as List? ?? const []).whereType<Map>().toList();
      final pct = total > 0 ? (paid / total).clamp(0.0, 1.0) : 0.0;
      body = Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          RkCard(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PersonAvatar(photoUrl: child['photo_url'] as String?, name: '${child['name']}', radius: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${child['name']}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text([if ('${child['class_name']}'.isNotEmpty) '${child['class_name']}', '${child['reg_number']}'].join('  |  '),
                        style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
                balance > 0 ? RkPill('Owing', cs.error) : const RkPill('Paid', Colors.green),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _Figure('Fee this term', naira(total))),
                Expanded(child: _Figure('Paid', naira(paid))),
                Expanded(child: _Figure('Balance', naira(balance), color: balance > 0 ? cs.error : Colors.green)),
              ]),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: cs.surfaceContainerHighest),
              ),
              if (fee['section_set'] != true) ...[
                const SizedBox(height: 12),
                const RkInfo('This child\'s class has no fee section yet. Please ask the school.', icon: Icons.warning_amber_rounded),
              ],
            ]),
          ),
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
                      Text('${naira(_n(w['amount']))} sent for checking', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text('Ref ${w['reference']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ]),
                  ),
                ]),
              ),
          ],
          if (balance > 0 && gateways.isNotEmpty) ...[
            const RkSection('Pay online'),
            const RkInfo('Pay the full balance with your card or bank on a secure page. Your receipt is ready as soon as the payment is confirmed.', icon: Icons.lock_outline),
            const SizedBox(height: 12),
            for (final g in gateways)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RkButton('Pay ${naira(balance)} with ${g['name']}', icon: Icons.credit_card, busy: _busy, onPressed: () => _payOnline('${g['id']}', '${g['name']}', balance)),
              ),
            const SizedBox(height: 4),
          ],
          if (balance > 0 && bank != null) ...[
            const RkSection('Pay by bank transfer'),
            RkCard(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Column(children: [
                _copyRow(context, 'Bank', '${bank['bank_name']}'),
                _copyRow(context, 'Account number', '${bank['account_number']}'),
                _copyRow(context, 'Account name', '${bank['account_name']}'),
              ]),
            ),
            RkInfo('Transfer ${naira(balance)}, then upload your receipt (photo or PDF) so the school can confirm it.', icon: Icons.info_outline),
            const SizedBox(height: 12),
            RkButton('Upload proof of payment', icon: Icons.upload_file, busy: _busy, onPressed: () => _upload(balance)),
          ] else if (balance > 0 && gateways.isEmpty) ...[
            const RkInfo('The school has not switched on online or bank payment yet. Please pay at the school.', icon: Icons.info_outline),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ParentPaymentsScreen(studentId: widget.studentId))),
            icon: const Icon(Icons.receipt_long),
            label: const Text('Payment history'),
          ),
        ]),
      );
    }
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [RkHeader(widget.name, subtitle: 'Fees for this term'), body]),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _Figure(this.label, this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: t.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: color))),
    ]);
  }
}
