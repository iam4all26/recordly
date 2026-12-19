import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api.dart';
import 'downloads.dart';
import 'state.dart';

/// App bar button that asks the server for a PDF ({filename, pdf (base64)}) and saves it (with the Open button afterwards).
class PdfButton extends ConsumerStatefulWidget {
  final String path;
  final Map<String, dynamic> Function() query;
  final String dialogTitle;
  final bool enabled;
  final Color? color; // pass Colors.white when the button sits on the coloured header
  /// Optional question asked first (a sheet, for example). Its answers are added to the query; null means cancelled.
  final Future<Map<String, dynamic>?> Function(BuildContext context)? ask;
  const PdfButton({super.key, required this.path, required this.query, this.dialogTitle = 'Save PDF', this.enabled = true, this.color, this.ask});

  @override
  ConsumerState<PdfButton> createState() => _PdfButtonState();
}

class _PdfButtonState extends ConsumerState<PdfButton> {
  bool _busy = false;

  Future<void> _go() async {
    Map<String, dynamic> extra = const {};
    if (widget.ask != null) {
      final a = await widget.ask!(context);
      if (a == null || !mounted) return;
      extra = a;
    }
    setState(() => _busy = true);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', widget.path, query: {...widget.query(), ...extra}) as Map);
      final saved = await saveDownload(
        dialogTitle: widget.dialogTitle,
        fileName: '${d['filename']}',
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The PDF could not be saved.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.primary;
    if (_busy) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: color)),
      );
    }
    return Tooltip(
      message: 'Save as PDF',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: widget.enabled ? _go : null,
        child: Opacity(
          opacity: widget.enabled ? 1 : 0.45,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.picture_as_pdf_outlined, size: 20, color: color),
              const SizedBox(width: 6),
              Text('Save as PDF', maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
            ]),
          ),
        ),
      ),
    );
  }
}
