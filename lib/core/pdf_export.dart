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
  const PdfButton({super.key, required this.path, required this.query, this.dialogTitle = 'Save PDF', this.enabled = true});

  @override
  ConsumerState<PdfButton> createState() => _PdfButtonState();
}

class _PdfButtonState extends ConsumerState<PdfButton> {
  bool _busy = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', widget.path, query: widget.query()) as Map);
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
    if (_busy) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }
    return IconButton(
      tooltip: 'Save as PDF',
      icon: const Icon(Icons.picture_as_pdf_outlined),
      onPressed: widget.enabled ? _go : null,
    );
  }
}
