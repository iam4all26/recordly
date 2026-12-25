import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api.dart';
import 'downloads.dart';
import 'state.dart';

/// Like PdfButton, for other file types: asks the server for {filename, file (base64)} and saves it (with the Open button afterwards).
class FileExportButton extends ConsumerStatefulWidget {
  final String path;
  final Map<String, dynamic> Function() query;
  final String dialogTitle;
  final String extension;
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final String label;
  final Color? color;
  const FileExportButton({
    super.key,
    required this.path,
    required this.query,
    this.dialogTitle = 'Save file',
    this.extension = 'xls',
    this.icon = Icons.table_chart_outlined,
    this.tooltip = 'Save as Excel',
    this.enabled = true,
    this.label = 'Excel',
    this.color,
  });

  @override
  ConsumerState<FileExportButton> createState() => _FileExportButtonState();
}

class _FileExportButtonState extends ConsumerState<FileExportButton> {
  bool _busy = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', widget.path, query: widget.query()) as Map);
      final saved = await saveDownload(
        dialogTitle: widget.dialogTitle,
        fileName: '${d['filename']}',
        allowedExtensions: [widget.extension],
        bytes: base64Decode('${d['file']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The file could not be saved.';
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
      message: widget.tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: widget.enabled ? _go : null,
        child: Opacity(
          opacity: widget.enabled ? 1 : 0.45,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(widget.icon, size: 20, color: color),
              const SizedBox(width: 6),
              Text(widget.label, maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
            ]),
          ),
        ),
      ),
    );
  }
}
