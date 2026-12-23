import 'package:flutter/material.dart';
import '../core/downloads.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

/// Files saved from the app (report cards, ID cards, transcripts and so on), for quick access.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  List<DownloadItem> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await loadDownloads();
    if (mounted) {
      setState(() {
        _items = l;
        _loading = false;
      });
    }
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _open(DownloadItem d) async {
    final err = await openDownload(d.path);
    if (err != null && mounted) {
      _say(err);
      _load();
    }
  }

  Future<void> _delete(DownloadItem d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this file?'),
        content: Text('${d.name} will be removed from this list and from the app. A copy you saved elsewhere is not touched.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await removeDownload(d);
      _load();
    }
  }

  String _size(int b) => b < 1024 ? '$b B' : b < 1048576 ? '${(b / 1024).toStringAsFixed(0)} KB' : '${(b / 1048576).toStringAsFixed(1)} MB';

  String _when(DateTime t) {
    final n = DateTime.now();
    final h = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (t.year == n.year && t.month == n.month && t.day == n.day) return 'Today, $h';
    final y = n.subtract(const Duration(days: 1));
    if (t.year == y.year && t.month == y.month && t.day == y.day) return 'Yesterday, $h';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${t.day} ${m[t.month - 1]} ${t.year}, $h';
  }

  IconData _icon(String n) {
    final e = n.toLowerCase().split('.').last;
    if (e == 'pdf') return Icons.picture_as_pdf_outlined;
    if (e == 'csv' || e == 'xlsx' || e == 'xls') return Icons.table_chart_outlined;
    return Icons.insert_drive_file_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
      RkHeader('Recent downloads', subtitle: 'Files saved from the app', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.download_done_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Nothing here yet. Reports, ID cards, transcripts and other files you save from the app will show up here.', textAlign: TextAlign.center),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: _items.length,
                    itemBuilder: (_, i) {
                      final d = _items[i];
                      return RkCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: AccentIcon(_icon(d.name), color: cs.primary, size: 42),
                          title: Text(d.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('${_when(d.time)}  |  ${_size(d.size)}'),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            TextButton(onPressed: () => _open(d), child: const Text('Open')),
                            IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(d)),
                          ]),
                          onTap: () => _open(d),
                        ),
                      );
                    },
                  ),
                ),
      ),
      ]),
    );
  }
}
