import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

class ReceiptScreen extends ConsumerStatefulWidget {
  final int number;
  const ReceiptScreen({super.key, required this.number});

  @override
  ConsumerState<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends ConsumerState<ReceiptScreen> {
  Map<String, dynamic>? _r;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'fees/receipt', query: {'number': widget.number});
      _r = Map<String, dynamic>.from(d as Map);
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() {});
  }

  String _text() {
    final r = _r!;
    final b = StringBuffer();
    b.writeln('${r['school_name']}');
    b.writeln('PAYMENT RECEIPT no. ${r['receipt_number']}');
    b.writeln('Date: ${r['date']}');
    b.writeln('Student: ${r['student']}${(r['reg_number'] ?? '').toString().isNotEmpty ? ' (${r['reg_number']})' : ''}');
    b.writeln('Class: ${r['class_name'] ?? ''}');
    b.writeln('${r['term']}, ${r['session'] ?? ''}');
    b.writeln('');
    for (final i in (r['items'] as List)) {
      b.writeln('${i['name']}: ${naira(i['amount'] as num)}');
    }
    b.writeln('');
    b.writeln('Total due: ${naira(r['expected'] as num)}');
    b.writeln('Total paid: ${naira(r['paid'] as num)}');
    b.writeln('Balance: ${naira(r['balance'] as num)}');
    return b.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppBar(title: Text('Receipt ${widget.number}')),
      body: _error != null
          ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
          : r == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r['school_name'].toString(), style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text('Receipt no. ${r['receipt_number']}'),
                        Text('Date: ${r['date']}'),
                        const Divider(height: 24),
                        Text(r['student'].toString(), style: Theme.of(context).textTheme.titleMedium),
                        if ((r['reg_number'] ?? '').toString().isNotEmpty) Text(r['reg_number'].toString()),
                        Text('${r['class_name'] ?? ''}  |  ${r['term']}, ${r['session'] ?? ''}'),
                        const Divider(height: 24),
                        for (final i in (r['items'] as List))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(children: [
                              Expanded(child: Text(i['name'].toString())),
                              Text(naira(i['amount'] as num)),
                            ]),
                          ),
                        const Divider(height: 24),
                        Row(children: [const Expanded(child: Text('Total due')), Text(naira(r['expected'] as num))]),
                        Row(children: [const Expanded(child: Text('Total paid')), Text(naira(r['paid'] as num))]),
                        Row(children: [
                          const Expanded(child: Text('Balance', style: TextStyle(fontWeight: FontWeight.w700))),
                          Text(naira(r['balance'] as num), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                        if ((r['method'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(r['method'].toString(), style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ]),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _text()));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(const SnackBar(content: Text('Receipt copied. Paste it into a message to share.')));
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy receipt text'),
                  ),
                ]),
    );
  }
}
