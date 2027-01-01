import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import '../core/thermal_print_button.dart';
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
  String _type = 'both'; // both, tuition or extra (shown only when the student has extra fees)

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await ref.read(appProvider.notifier).cachedGet('fees/receipt', query: {'number': widget.number, 'type': _type});
      _r = Map<String, dynamic>.from(d as Map);
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() {});
  }

  String _text() {
    final r = _r!;
    final b = StringBuffer();
    b.writeln('${r['school_name']}');
    b.writeln('${_type == 'extra' ? 'EXTRA FEES RECEIPT' : _type == 'tuition' ? 'TUITION RECEIPT' : 'PAYMENT RECEIPT'} no. ${r['receipt_number']}');
    b.writeln('Date: ${r['date']}');
    b.writeln('Student: ${r['student']}${(r['reg_number'] ?? '').toString().isNotEmpty ? ' (${r['reg_number']})' : ''}');
    b.writeln('Class: ${r['class_name'] ?? ''}');
    b.writeln('${r['term']}, ${r['session'] ?? ''}');
    b.writeln('');
    for (final i in (r['items'] as List)) {
      b.writeln('${i['name']}: ${naira(i['amount'] as num)}');
    }
    final pays = (r['payments'] as List?) ?? const [];
    if (pays.length > 1) {
      b.writeln('');
      b.writeln('Payments received:');
      for (final p in pays) {
        b.writeln('${p['date'].toString().split(' ').first}: ${naira(p['amount'] as num)}');
      }
    }
    b.writeln('');
    b.writeln('Total due: ${naira(r['expected'] as num)}');
    b.writeln('Total paid: ${naira(r['paid'] as num)}');
    b.writeln('Balance: ${naira(r['balance'] as num)}');
    return b.toString().trim();
  }

  Widget _line(String label, String value, {bool bold = false, Color? color}) {
    final st = TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [Expanded(child: Text(label, style: st)), Text(value, style: st)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('Receipt ${widget.number}'), actions: [
        ThermalPrintButton(path: 'fees/receipt/pdf', query: () => {'number': widget.number, 'type': _type}, enabled: _r != null),
        PdfButton(path: 'fees/receipt/pdf', query: () => {'number': widget.number, 'type': _type}, dialogTitle: 'Save receipt', enabled: _r != null),
      ]),
      body: _error != null
          ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
          : r == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  if (r['has_extra'] == true) ...[
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'both', label: Text('Full')),
                        ButtonSegment(value: 'tuition', label: Text('Tuition')),
                        ButtonSegment(value: 'extra', label: Text('Extra fees')),
                      ],
                      selected: {_type},
                      onSelectionChanged: (v) {
                        setState(() => _type = v.first);
                        _load();
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(gradient: brandGradient(cs)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r['school_name'].toString(),
                              style: t.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 10),
                          Text(_type == 'extra' ? 'EXTRA FEES RECEIPT' : _type == 'tuition' ? 'TUITION RECEIPT' : 'PAYMENT RECEIPT',
                              style: TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 1.2)),
                          Text('No. ${r['receipt_number']}',
                              style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('${r['date']}', style: const TextStyle(color: Colors.white70)),
                        ]),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            PersonAvatar(name: r['student'].toString(), radius: 22, studentId: int.tryParse('${r['student_id']}')),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(r['student'].toString(),
                                    style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                                if ((r['reg_number'] ?? '').toString().isNotEmpty)
                                  Text(r['reg_number'].toString(), style: t.bodySmall),
                                Text('${r['class_name'] ?? ''}  |  ${r['term']}, ${r['session'] ?? ''}',
                                    style: t.bodySmall),
                              ]),
                            ),
                          ]),
                          const Divider(height: 28),
                          for (final i in (r['items'] as List))
                            _line(i['name'].toString(), naira(i['amount'] as num)),
                          if (((r['payments'] as List?) ?? const []).length > 1) ...[
                            const Divider(height: 28),
                            Text('Payments received', style: t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            for (final p in (r['payments'] as List))
                              _line(p['date'].toString().split(' ').first, naira(p['amount'] as num)),
                          ],
                          const Divider(height: 28),
                          _line('Total due', naira(r['expected'] as num)),
                          _line('Total paid', naira(r['paid'] as num), bold: true),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: ((r['balance'] as num) <= 0 ? Colors.green : Colors.red)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: _line(
                              (r['balance'] as num) <= 0 ? 'Fully paid' : 'Balance',
                              naira(r['balance'] as num),
                              bold: true,
                              color: (r['balance'] as num) <= 0 ? Colors.green.shade700 : Colors.red.shade700,
                            ),
                          ),
                          if ((r['method'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(r['method'].toString(), style: t.bodySmall),
                          ],
                        ]),
                      ),
                    ]),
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
