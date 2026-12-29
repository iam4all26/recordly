import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';

/// Staff: the CBT picture library. Upload a graph or diagram, copy its code (for example [img:12]) and write it
/// inside a question, or in place of an option's text, in the question bank.
class CbtImagesScreen extends ConsumerStatefulWidget {
  const CbtImagesScreen({super.key});

  @override
  ConsumerState<CbtImagesScreen> createState() => _CbtImagesState();
}

class _CbtImagesState extends ConsumerState<CbtImagesScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'cbt/images', query: {'q': _search.text.trim()});
      final list = (d is Map && d['images'] is List) ? d['images'] as List : const [];
      if (!mounted) return;
      setState(() {
        _items = [for (final e in list) Map<String, dynamic>.from(e as Map)];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _upload() async {
    final pick = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (pick == null || pick.files.isEmpty || pick.files.first.bytes == null || !mounted) return;
    final f = pick.files.first;
    final ctl = TextEditingController(text: f.name.replaceAll(RegExp(r'\.[^.]*$'), ''));
    final title = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Picture title'),
        content: TextField(controller: ctl, maxLength: 120, decoration: const InputDecoration(hintText: 'For example: Graph of speed against time')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('Upload')),
        ],
      ),
    );
    if (title == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final d = await ref.read(appProvider.notifier).authedUpload('cbt/images', fileField: 'file', bytes: f.bytes!, filename: f.name, fields: {'title': title});
      if (mounted) _snack('Saved. Use ${d is Map ? d['token'] : 'its code'} in a question.');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> it) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this picture?'),
        content: const Text('A picture used in a question cannot be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'cbt/images/delete', body: {'id': it['id']});
      await _load();
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final app = ref.watch(appProvider);
    final base = app.school?.apiBase ?? '';
    final token = ref.read(appProvider.notifier).debugToken;
    return Scaffold(
      appBar: AppBar(title: const Text('Question pictures')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _upload,
        icon: const Icon(Icons.add_photo_alternate_outlined),
        label: Text(_busy ? 'Uploading...' : 'Upload picture'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by title or number', border: OutlineInputBorder()),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
                  : _items.isEmpty
                      ? const Center(child: Text('No pictures yet.'))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                          itemCount: _items.length,
                          itemBuilder: (c, i) {
                            final it = _items[i];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                contentPadding: const EdgeInsets.all(10),
                                leading: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    width: 64,
                                    height: 64,
                                    child: Image.network(
                                      '${base}cbt/image?id=${it['id']}',
                                      headers: {'Authorization': 'Bearer ${token ?? ''}'},
                                      fit: BoxFit.cover,
                                      errorBuilder: (c, e, s) => const Icon(Icons.broken_image_outlined),
                                    ),
                                  ),
                                ),
                                title: Text('${it['title']}'.isEmpty ? 'Picture' : '${it['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: Text('${it['subject'] ?? ''}  ${it['kb']} KB\n${it['token']}', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700)),
                                isThreeLine: true,
                                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                  IconButton(
                                    tooltip: 'Copy code',
                                    icon: const Icon(Icons.copy),
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: '${it['token']}'));
                                      _snack('Copied ${it['token']}');
                                    },
                                  ),
                                  IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(it)),
                                ]),
                              ),
                            );
                          },
                        ),
        ),
      ]),
    );
  }
}
