import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../screens/printer_settings_screen.dart';
import 'api.dart';
import 'state.dart';
import 'thermal_printer.dart';

/// App bar button next to the PDF button: asks the server for the same PDF and prints it on the Bluetooth receipt printer.
class ThermalPrintButton extends ConsumerStatefulWidget {
  final String path; // the PDF route, for example fees/receipt/pdf
  final Map<String, dynamic> Function() query;
  final bool enabled;
  final Color? color;
  const ThermalPrintButton({super.key, required this.path, required this.query, this.enabled = true, this.color});

  @override
  ConsumerState<ThermalPrintButton> createState() => _ThermalPrintButtonState();
}

class _ThermalPrintButtonState extends ConsumerState<ThermalPrintButton> {
  bool _busy = false;

  void _say(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _go() async {
    if (await ThermalPrinter.saved() == null) {
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrinterSettingsScreen()));
      if (await ThermalPrinter.saved() == null) return;
    }
    setState(() => _busy = true);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', widget.path, query: widget.query()) as Map);
      err = await ThermalPrinter.printPdf(base64Decode('${d['pdf']}'));
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'It could not be printed.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _say(err ?? 'Sent to the printer.');
  }

  @override
  Widget build(BuildContext context) {
    // The receipt printer is for the admin, the bursar and the store keeper (who sell and collect).
    final roles = ref.read(appProvider).profile?.roles ?? const <String>[];
    if (!roles.any(const {'admin', 'bursar', 'store_keeper'}.contains)) return const SizedBox.shrink();
    final color = widget.color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.primary;
    if (_busy) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: color)),
      );
    }
    return Tooltip(
      message: 'Print on receipt printer',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: widget.enabled ? _go : null,
        onLongPress: widget.enabled
            ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrinterSettingsScreen()))
            : null,
        child: Opacity(
          opacity: widget.enabled ? 1 : 0.45,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.print_outlined, size: 20, color: color),
              const SizedBox(width: 6),
              Text('Print', maxLines: 1, softWrap: false, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
            ]),
          ),
        ),
      ),
    );
  }
}
