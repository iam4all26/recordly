import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api.dart';
import '../core/lesson_pack.dart';
import '../core/offline.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

/// Videos, audio and YouTube links attached to one lesson topic. Same list as the website's Lesson Media panel.
class LessonMediaScreen extends ConsumerStatefulWidget {
  final int topicId;
  final String title;
  const LessonMediaScreen({super.key, required this.topicId, required this.title});
  @override
  ConsumerState<LessonMediaScreen> createState() => _LessonMediaScreenState();
}

class _LessonMediaScreenState extends ConsumerState<LessonMediaScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _canAdd = false;
  int _maxMb = 50;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  final Set<int> _saved = {}; // videos and audio that are saved on this phone

  AppController get _ctrl => ref.read(appProvider.notifier);
  String get _scope => OfflineStore.scopeOf(ref.read(appProvider));

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load() async {
    final q = {'topic_id': widget.topicId};
    final key = LessonPack.key('lessons/media', q);
    try {
      dynamic raw;
      try {
        raw = await _ctrl.authed('GET', 'lessons/media', query: q);
        await LessonPack.refresh(_scope, key, raw);
      } on ApiException catch (e) {
        if (!e.isNetwork) rethrow;
        final hit = await LessonPack.get(_scope, key);
        if (hit == null) rethrow;
        raw = hit.data; // the downloaded copy
      }
      final d = Map<String, dynamic>.from(raw as Map);
      _items = ((d['media'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _canAdd = d['can_add'] == true;
      _maxMb = (d['max_mb'] as num?)?.toInt() ?? 50;
      _error = null;
      _saved.clear();
      for (final m in _items) {
        final id = (m['id'] as num?)?.toInt();
        if (id != null && await LessonPack.mediaFile(_scope, id) != null) _saved.add(id);
      }
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _addYoutube() async {
    final link = TextEditingController();
    final title = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add a YouTube video'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: link, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'YouTube link or video ID')),
          const SizedBox(height: 8),
          TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Title (optional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
        ],
      ),
    );
    final l = link.text.trim();
    final t = title.text.trim();
    link.dispose();
    title.dispose();
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _ctrl.authed('POST', 'lessons/media/add', body: {'topic_id': widget.topicId, 'mode': 'youtube', 'youtube_input': l, 'title': t});
      _say('Video added.');
      await _load();
    } on ApiException catch (e) {
      _say(e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _addFile() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['mp4', 'webm', 'mp3', 'm4a', 'ogg'], withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) {
      _say('That file could not be read. Try another one.');
      return;
    }
    if (bytes.length > _maxMb * 1024 * 1024) {
      _say('The file is over $_maxMb MB. For longer videos, use a YouTube link.');
      return;
    }
    setState(() => _busy = true);
    try {
      await _ctrl.authedUpload('lessons/media/add',
          fileField: 'file', bytes: bytes, filename: f.name, fields: {'topic_id': '${widget.topicId}', 'mode': 'file', 'title': f.name});
      _say('File uploaded.');
      await _load();
    } on ApiException catch (e) {
      _say(e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this item?'),
        content: Text('"${m['title']}" will be removed from this lesson.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _ctrl.authed('POST', 'lessons/media/delete', body: {'media_id': m['id']});
      await _load();
    } on ApiException catch (e) {
      _say(e.message);
    }
  }

  Future<void> _open(Map<String, dynamic> m) async {
    final id = (m['id'] as num?)?.toInt();
    if (id != null && m['type'] != 'youtube') {
      final local = await LessonPack.mediaFile(_scope, id);
      if (local != null) {
        final r = await OpenFilex.open(local);
        if (r.type != ResultType.done) _say('Could not open the saved file.');
        return;
      }
    }
    final ok = await launchUrl(Uri.parse(m['url'].toString()), mode: LaunchMode.externalApplication);
    if (!ok) _say('Could not open this item. If you have no internet, download your lessons first (Lesson Notes, Offline lessons).');
  }

  IconData _icon(String? type) => type == 'youtube' ? Icons.smart_display : (type == 'audio' ? Icons.audiotrack : Icons.movie);

  String _size(dynamic b) {
    final n = (b as num?)?.toDouble();
    if (n == null || n <= 0) return '';
    return n >= 1048576 ? '${(n / 1048576).toStringAsFixed(1)} MB' : '${(n / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(children: [
        RkHeader('Lesson media', subtitle: 'Videos, audio and links', trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.video_library_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            )),
        Expanded(
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
                    Text(widget.title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('Videos, audio and YouTube links for this topic.', style: t.bodySmall),
                    const SizedBox(height: 12),
                    if (_canAdd)
                      Row(children: [
                        Expanded(child: FilledButton.icon(onPressed: _busy ? null : _addYoutube, icon: const Icon(Icons.link), label: const Text('YouTube link'))),
                        const SizedBox(width: 8),
                        Expanded(child: OutlinedButton.icon(onPressed: _busy ? null : _addFile, icon: const Icon(Icons.upload_file), label: const Text('Upload file'))),
                      ]),
                    if (_canAdd) ...[
                      const SizedBox(height: 6),
                      Text('MP4 or WebM video, MP3, M4A or OGG audio, up to $_maxMb MB.', style: t.bodySmall),
                    ],
                    if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
                    const SizedBox(height: 12),
                    if (_items.isEmpty)
                      const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: Text('Nothing has been added to this lesson yet.')))
                    else
                      for (final m in _items)
                        RkCard(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            leading: Icon(_icon(m['type']?.toString()), color: Theme.of(context).colorScheme.primary),
                            title: Text(m['title'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                            subtitle: Text([
                              if (m['type'] == 'youtube') 'YouTube' else if (m['type'] == 'audio') 'Audio' else 'Video',
                              _size(m['size']),
                              if (_saved.contains((m['id'] as num?)?.toInt())) 'Saved on this phone',
                              if (m['uploader'] != null) m['uploader'].toString(),
                            ].where((e) => e.isNotEmpty).join('  |  ')),
                            onTap: () => _open(m),
                            trailing: m['can_delete'] == true
                                ? IconButton(tooltip: 'Remove', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(m))
                                : const Icon(Icons.open_in_new, size: 18),
                          ),
                        ),
                  ]),
                ),
        ),
      ]),
    );
  }
}
