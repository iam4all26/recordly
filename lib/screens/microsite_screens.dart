import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

Widget _msHeader(BuildContext context, String title, String subtitle, IconData icon, {Widget? bottom}) {
  return CurvedHeader(
    padding: EdgeInsets.fromLTRB(12, 0, 12, bottom == null ? 26 : 8),
    curve: 24,
    child: SafeArea(
      bottom: false,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Material(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            const SizedBox(width: 8),
          ]),
        ),
        if (bottom != null) bottom,
      ]),
    ),
  );
}

String _msErr(Object e, String fallback) => e is ApiException ? (e.isNetwork ? 'No connection. Check your internet and try again.' : e.message) : fallback;

List<Map<String, dynamic>> _msList(dynamic v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

void _msSnack(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Future<bool> _msConfirm(BuildContext context, String title, String body, {String action = 'Delete'}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
      ],
    ),
  );
  return ok == true;
}

/// Lets the user pick a picture and returns its bytes and name, or null.
Future<PlatformFile?> _msPickImage() async {
  final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
  if (r == null || r.files.isEmpty || r.files.first.bytes == null) return null;
  return r.files.first;
}

Widget _msCard(BuildContext context, List<Widget> children, {VoidCallback? onTap}) {
  final cs = Theme.of(context).colorScheme;
  return InkWell(
    borderRadius: BorderRadius.circular(22),
    onTap: onTap,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    ),
  );
}

Widget _msPicture(String? url, {double height = 140}) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: SizedBox(
      width: double.infinity,
      height: height,
      child: url == null
          ? Container(color: Colors.black12, child: const Center(child: Icon(Icons.image_outlined, size: 40, color: Colors.black38)))
          : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: Colors.black12, child: const Center(child: Icon(Icons.broken_image_outlined)))),
    ),
  );
}

/// Icons offered for website items (names are the website's Bootstrap icons).
const _msIcons = <String, String>{
  'bi-star-fill': 'Star',
  'bi-shield-check': 'Safety',
  'bi-book': 'Book',
  'bi-mortarboard': 'Graduation',
  'bi-trophy-fill': 'Trophy',
  'bi-award': 'Award',
  'bi-heart-fill': 'Heart',
  'bi-people-fill': 'People',
  'bi-lightbulb': 'Idea',
  'bi-clock': 'Clock',
  'bi-cup-hot': 'Break',
  'bi-bus-front': 'Bus',
  'bi-music-note': 'Music',
  'bi-palette': 'Art',
  'bi-globe': 'Globe',
  'bi-laptop': 'Computer',
  'bi-flower1': 'Nature',
};

/// One field of a list item.
class _F {
  final String key, label;
  final int lines;
  final String? hint;
  const _F(this.key, this.label, {this.lines = 1, this.hint});
}

/// Editable list (add, edit, move, delete) that is saved as a whole, like the website's builder.
class _ListEditor extends StatefulWidget {
  final List<Map<String, String>> items;
  final List<_F> fields;
  final String titleKey, subtitleKey, addLabel, emptyText;
  final String? iconKey, imageKey;
  final int max;
  final Future<String?> Function(List<Map<String, String>> items) onSave;
  final Future<Map<String, String>?> Function()? onPickImage; // returns {path, url}
  const _ListEditor({
    required this.items,
    required this.fields,
    required this.titleKey,
    required this.subtitleKey,
    required this.addLabel,
    required this.emptyText,
    required this.onSave,
    this.iconKey,
    this.imageKey,
    this.onPickImage,
    this.max = 40,
  });

  @override
  State<_ListEditor> createState() => _ListEditorState();
}

class _ListEditorState extends State<_ListEditor> {
  late List<Map<String, String>> _items;
  bool _dirty = false, _saving = false;

  @override
  void initState() {
    super.initState();
    _items = widget.items.map((e) => Map<String, String>.from(e)).toList();
  }

  Future<void> _edit(int? index) async {
    final start = index == null ? <String, String>{} : Map<String, String>.from(_items[index]);
    final r = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ItemSheet(item: start, fields: widget.fields, iconKey: widget.iconKey, imageKey: widget.imageKey, onPickImage: widget.onPickImage, isNew: index == null),
    );
    if (r == null) return;
    setState(() {
      if (index == null) {
        _items.add(r);
      } else {
        _items[index] = r;
      }
      _dirty = true;
    });
  }

  void _move(int i, int d) {
    final j = i + d;
    if (j < 0 || j >= _items.length) return;
    setState(() {
      final t = _items.removeAt(i);
      _items.insert(j, t);
      _dirty = true;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final err = await widget.onSave(_items);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (err == null) _dirty = false;
    });
    _msSnack(context, err ?? 'Saved.');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), children: [
          if (_items.isEmpty) Padding(padding: const EdgeInsets.all(30), child: Center(child: Text(widget.emptyText, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)))),
          for (var i = 0; i < _items.length; i++)
            _msCard(context, onTap: () => _edit(i), [
              Row(children: [
                if (widget.imageKey != null && (_items[i]['image_url'] ?? '').isNotEmpty)
                  Padding(padding: const EdgeInsets.only(right: 12), child: SizedBox(width: 64, height: 64, child: _msPicture(_items[i]['image_url'], height: 64))),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_items[i][widget.titleKey] ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    if ((_items[i][widget.subtitleKey] ?? '').isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: 3), child: Text(_items[i][widget.subtitleKey]!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))),
                  ]),
                ),
              ]),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                IconButton(visualDensity: VisualDensity.compact, onPressed: i == 0 ? null : () => _move(i, -1), icon: const Icon(Icons.arrow_upward, size: 20)),
                IconButton(visualDensity: VisualDensity.compact, onPressed: i == _items.length - 1 ? null : () => _move(i, 1), icon: const Icon(Icons.arrow_downward, size: 20)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    if (!await _msConfirm(context, 'Remove this item?', _items[i][widget.titleKey] ?? '', action: 'Remove')) return;
                    setState(() {
                      _items.removeAt(i);
                      _dirty = true;
                    });
                  },
                  icon: Icon(Icons.delete_outline, size: 20, color: Colors.red.shade700),
                ),
              ]),
            ]),
          if (_items.length < widget.max)
            OutlinedButton.icon(onPressed: () => _edit(null), icon: const Icon(Icons.add), label: Text(widget.addLabel)),
        ]),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(onPressed: (_dirty && !_saving) ? _save : null, icon: const Icon(Icons.save), label: Text(_saving ? 'Saving...' : 'Save changes')),
          ),
        ),
      ),
    ]);
  }
}

class _ItemSheet extends StatefulWidget {
  final Map<String, String> item;
  final List<_F> fields;
  final String? iconKey, imageKey;
  final bool isNew;
  final Future<Map<String, String>?> Function()? onPickImage;
  const _ItemSheet({required this.item, required this.fields, required this.iconKey, required this.imageKey, required this.onPickImage, required this.isNew});

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final Map<String, TextEditingController> _c;
  late Map<String, String> _v;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _v = Map<String, String>.from(widget.item);
    _c = {for (final f in widget.fields) f.key: TextEditingController(text: _v[f.key] ?? '')};
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _busy = true);
    final r = await widget.onPickImage!();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r != null) {
        _v['image_path'] = r['path'] ?? '';
        _v['image_url'] = r['url'] ?? '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final iconKey = widget.iconKey;
    final icons = Map<String, String>.from(_msIcons);
    if (iconKey != null && (_v[iconKey] ?? '').isNotEmpty && !icons.containsKey(_v[iconKey])) icons[_v[iconKey]!] = _v[iconKey]!;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.isNew ? 'Add item' : 'Edit item', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          for (final f in widget.fields) ...[
            TextField(controller: _c[f.key], minLines: 1, maxLines: f.lines, decoration: InputDecoration(labelText: f.label, hintText: f.hint)),
            const SizedBox(height: 10),
          ],
          if (iconKey != null) ...[
            PickField<String>(
              value: (_v[iconKey] ?? '').isEmpty ? icons.keys.first : _v[iconKey],
              decoration: const InputDecoration(labelText: 'Icon'),
              items: [for (final e in icons.entries) DropdownMenuItem<String>(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _v[iconKey] = v ?? icons.keys.first),
            ),
            const SizedBox(height: 10),
          ],
          if (widget.imageKey != null && widget.onPickImage != null) ...[
            if ((_v['image_url'] ?? '').isNotEmpty) _msPicture(_v['image_url'], height: 120),
            const SizedBox(height: 6),
            OutlinedButton.icon(onPressed: _busy ? null : _pick, icon: const Icon(Icons.photo_camera), label: Text(_busy ? 'Uploading...' : ((_v['image_url'] ?? '').isEmpty ? 'Choose picture' : 'Change picture'))),
            const SizedBox(height: 10),
          ],
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton(
              onPressed: _busy
                  ? null
                  : () {
                      final out = Map<String, String>.from(_v);
                      for (final f in widget.fields) {
                        out[f.key] = _c[f.key]!.text.trim();
                      }
                      if ((out[widget.fields.first.key] ?? '').isEmpty) {
                        _msSnack(context, '${widget.fields.first.label} is required.');
                        return;
                      }
                      if (iconKey != null && (out[iconKey] ?? '').isEmpty) out[iconKey] = icons.keys.first;
                      Navigator.pop(context, out);
                    },
              child: const Text('Done'),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Website builder: pictures, academic stages and the list sections (what sets us apart, campus life, daily rhythm, milestones, testimonials).
class MicrositeBuilderScreen extends ConsumerStatefulWidget {
  const MicrositeBuilderScreen({super.key});

  @override
  ConsumerState<MicrositeBuilderScreen> createState() => _MicrositeBuilderScreenState();
}

class _MicrositeBuilderScreenState extends ConsumerState<MicrositeBuilderScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _d = {};
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'microsite/content') as Map);
      _error = null;
    } catch (e) {
      _error = _msErr(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<Map<String, String>?> _upload(String target, {int? id}) async {
    final f = await _msPickImage();
    if (f == null) return null;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authedUpload('microsite/image',
          fileField: 'file', bytes: f.bytes!, filename: f.name, fields: {'target': target, if (id != null) 'id': '$id'}) as Map);
      return {'path': '${d['path']}', 'url': '${d['url']}'};
    } catch (e) {
      if (mounted) _msSnack(context, _msErr(e, 'The picture could not be uploaded.'));
      return null;
    }
  }

  Future<String?> _save(String key, List<Map<String, String>> items) async {
    try {
      await ref.read(appProvider.notifier).authed('POST', 'microsite/content/save', body: {key: items});
      return null;
    } catch (e) {
      return _msErr(e, 'Could not save. Please try again.');
    }
  }

  List<Map<String, String>> _strs(String key, List<String> keys) =>
      _msList(_d[key]).map((e) => {for (final k in keys) k: '${e[k] ?? ''}'}).toList();

  Widget _images() {
    final imgs = Map<String, dynamic>.from(_d['images'] as Map? ?? {});
    final sections = _msList(_d['sections']);
    Widget tile(String label, String target, {int? id, String? url, String? hint}) {
      final key = '$target${id ?? ''}';
      return _msCard(context, [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        if (hint != null) Text(hint, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        _msPicture(url),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy.contains(key)
              ? null
              : () async {
                  setState(() => _busy.add(key));
                  final r = await _upload(target, id: id);
                  if (r != null) await _load();
                  if (mounted) setState(() => _busy.remove(key));
                },
          icon: const Icon(Icons.photo_camera),
          label: Text(_busy.contains(key) ? 'Uploading...' : (url == null ? 'Choose picture' : 'Change picture')),
        ),
      ]);
    }

    Future<void> editStage(Map<String, dynamic> s) async {
      final c = TextEditingController(text: '${s['description'] ?? ''}');
      final ok = await showDialog<bool>(
        context: context,
        builder: (dc) => AlertDialog(
          title: Text('${s['name']} text'),
          content: TextField(controller: c, maxLines: 5, decoration: const InputDecoration(hintText: 'Shown under this stage on the website')),
          actions: [TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Text('Save'))],
        ),
      );
      final text = c.text.trim();
      c.dispose();
      if (ok != true) return;
      try {
        await ref.read(appProvider.notifier).authed('POST', 'microsite/section', body: {'section_id': s['id'], 'description': text});
        await _load();
        if (mounted) {
          _msSnack(context, 'Academic stage text updated successfully.');
        }
      } catch (e) {
        if (mounted) _msSnack(context, _msErr(e, 'Could not save.'));
      }
    }

    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
      tile('Hero picture', 'hero', url: (imgs['hero'] as Map?)?['url'] as String?, hint: 'Big picture at the top of the website'),
      tile('About picture', 'about', url: (imgs['about'] as Map?)?['url'] as String?),
      tile('Proprietor photo', 'proprietor', url: (imgs['proprietor'] as Map?)?['url'] as String?),
      tile('Daily rhythm picture', 'timeline', url: (imgs['timeline'] as Map?)?['url'] as String?),
      if (sections.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 8, bottom: 10), child: Text('Academic stages', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
      for (final s in sections) ...[
        tile('${s['name']}', 'section', id: (s['id'] as num).toInt(), url: s['image_url'] as String?),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: OutlinedButton.icon(onPressed: () => editStage(s), icon: const Icon(Icons.edit), label: Text('Edit ${s['name']} text')),
        ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    const tabs = ['Pictures', 'Set us apart', 'Campus life', 'Daily rhythm', 'Milestones', 'Testimonials'];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        body: Column(children: [
          _msHeader(
            context,
            'Website builder',
            'Pictures and sections of your public website',
            Icons.web,
            bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, indicatorColor: Colors.white, labelColor: Colors.white, unselectedLabelColor: Colors.white70, dividerColor: Colors.transparent, tabs: [for (final t in tabs) Tab(text: t)]),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                    : TabBarView(children: [
                        _images(),
                        _ListEditor(
                          items: _strs('pillars', ['title', 'description', 'icon']),
                          fields: const [_F('title', 'Title'), _F('description', 'Description', lines: 4)],
                          iconKey: 'icon',
                          titleKey: 'title',
                          subtitleKey: 'description',
                          addLabel: 'Add a point',
                          emptyText: 'Nothing here yet. Add what makes your school different.',
                          onSave: (l) => _save('pillars', l),
                        ),
                        _ListEditor(
                          items: _strs('experiences', ['title', 'description', 'image_path', 'image_url']),
                          fields: const [_F('title', 'Title'), _F('description', 'Description', lines: 4)],
                          imageKey: 'image_path',
                          onPickImage: () => _upload('experience'),
                          titleKey: 'title',
                          subtitleKey: 'description',
                          addLabel: 'Add an experience',
                          emptyText: 'No campus experiences yet.',
                          onSave: (l) => _save('experiences', l),
                        ),
                        _ListEditor(
                          items: _strs('timeline', ['time', 'title', 'description', 'icon']),
                          fields: const [_F('title', 'Title', hint: 'e.g. Morning assembly'), _F('time', 'Time', hint: 'e.g. 7:30 AM'), _F('description', 'Description', lines: 3)],
                          iconKey: 'icon',
                          titleKey: 'title',
                          subtitleKey: 'time',
                          addLabel: 'Add a step',
                          emptyText: 'Add the steps of a normal school day.',
                          onSave: (l) => _save('timeline', l),
                        ),
                        _ListEditor(
                          items: _strs('achievements', ['badge', 'title', 'description', 'icon']),
                          fields: const [_F('title', 'Title'), _F('badge', 'Badge', hint: 'e.g. 2025'), _F('description', 'Description', lines: 3)],
                          iconKey: 'icon',
                          titleKey: 'title',
                          subtitleKey: 'badge',
                          addLabel: 'Add a milestone',
                          emptyText: 'Add awards and milestones.',
                          onSave: (l) => _save('achievements', l),
                        ),
                        _ListEditor(
                          items: _strs('testimonials', ['quote', 'author', 'role', 'category']),
                          fields: const [_F('quote', 'Quote', lines: 5), _F('author', 'Name'), _F('role', 'Role', hint: 'e.g. Parent of a JSS 2 student'), _F('category', 'Category', hint: 'Parent, Student, Alumni')],
                          titleKey: 'author',
                          subtitleKey: 'quote',
                          addLabel: 'Add a testimonial',
                          emptyText: 'Add what parents and students say about the school.',
                          onSave: (l) => _save('testimonials', l),
                        ),
                      ]),
          ),
        ]),
      ),
    );
  }
}

/// Custom website pages (About Us, Admissions policy...).
class MicrositePagesScreen extends ConsumerStatefulWidget {
  const MicrositePagesScreen({super.key});

  @override
  ConsumerState<MicrositePagesScreen> createState() => _MicrositePagesScreenState();
}

class _MicrositePagesScreenState extends ConsumerState<MicrositePagesScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _pages = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'microsite/pages') as Map);
      _pages = _msList(d['pages']);
      _error = null;
    } catch (e) {
      _error = _msErr(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _PageEditScreen(id: id)));
    _load();
  }

  Future<void> _move(Map<String, dynamic> p, String dir) async {
    try {
      await ref.read(appProvider.notifier).authed('POST', 'microsite/pages/move', body: {'id': p['id'], 'direction': dir});
      await _load();
    } catch (e) {
      if (mounted) _msSnack(context, _msErr(e, 'Could not move the page.'));
    }
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    if (!await _msConfirm(context, 'Delete this page?', '${p['title']}')) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'microsite/pages/delete', body: {'id': p['id']});
      await _load();
      if (mounted) _msSnack(context, 'Page deleted successfully.');
    } catch (e) {
      if (mounted) _msSnack(context, _msErr(e, 'Could not delete.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _msHeader(context, 'Website pages', 'About Us, admissions policy and other pages', Icons.article),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              SizedBox(width: double.infinity, height: 50, child: FilledButton.icon(onPressed: () => _open(0), icon: const Icon(Icons.add), label: const Text('New page'))),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading)
                const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
              else if (_pages.isEmpty && _error == null)
                Padding(padding: const EdgeInsets.all(30), child: Center(child: Text('No pages yet.', style: TextStyle(color: cs.onSurfaceVariant))))
              else
                for (var i = 0; i < _pages.length; i++)
                  _msCard(context, onTap: () => _open((_pages[i]['id'] as num).toInt()), [
                    Row(children: [
                      Expanded(child: Text('${_pages[i]['title']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: (_pages[i]['is_published'] == true ? Colors.green : Colors.orange).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                        child: Text(_pages[i]['is_published'] == true ? 'Published' : 'Draft', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _pages[i]['is_published'] == true ? Colors.green.shade700 : Colors.orange.shade800)),
                      ),
                    ]),
                    Text('/${_pages[i]['slug']}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      IconButton(visualDensity: VisualDensity.compact, onPressed: i == 0 ? null : () => _move(_pages[i], 'up'), icon: const Icon(Icons.arrow_upward, size: 20)),
                      IconButton(visualDensity: VisualDensity.compact, onPressed: i == _pages.length - 1 ? null : () => _move(_pages[i], 'down'), icon: const Icon(Icons.arrow_downward, size: 20)),
                      IconButton(visualDensity: VisualDensity.compact, onPressed: () => _delete(_pages[i]), icon: Icon(Icons.delete_outline, size: 20, color: Colors.red.shade700)),
                    ]),
                  ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _PageEditScreen extends ConsumerStatefulWidget {
  final int id; // 0 = new
  const _PageEditScreen({required this.id});

  @override
  ConsumerState<_PageEditScreen> createState() => _PageEditScreenState();
}

class _PageEditScreenState extends ConsumerState<_PageEditScreen> {
  bool _loading = true, _saving = false, _published = true, _lossy = false;
  String? _error;
  final _title = TextEditingController();
  final _slug = TextEditingController();
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.id == 0) {
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _slug.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'microsite/pages', query: {'id': widget.id}) as Map);
      _title.text = '${d['title']}';
      _slug.text = '${d['slug']}';
      _text.text = '${d['content_text']}';
      _published = d['is_published'] == true;
      _lossy = d['lossy'] == true;
    } catch (e) {
      _error = _msErr(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      _msSnack(context, 'Page title is required.');
      return;
    }
    if (_lossy && !await _msConfirm(context, 'Simplify this page?', 'This page has pictures, tables or other formatting that cannot be edited here. Saving will keep only the text. To keep it exactly, edit it on the website instead.', action: 'Save anyway')) return;
    setState(() => _saving = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'microsite/pages', body: {
        'id': widget.id,
        'title': _title.text.trim(),
        'slug': _slug.text.trim(),
        'content_text': _text.text,
        'is_published': _published,
      }) as Map);
      if (mounted) {
        _msSnack(context, '${d['message']}');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        _msSnack(context, _msErr(e, 'Could not save.'));
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _msHeader(context, widget.id == 0 ? 'New page' : 'Edit page', 'Shown on your public website', Icons.edit_document),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                  if (_error != null) ErrorBox(_error!),
                  if (_lossy)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                      child: const Text('This page has pictures or formatting that is not shown here. Saving keeps only the text.'),
                    ),
                  TextField(controller: _title, decoration: const InputDecoration(labelText: 'Page title')),
                  const SizedBox(height: 12),
                  TextField(controller: _slug, decoration: const InputDecoration(labelText: 'Web address (optional)', helperText: 'Letters, numbers and dashes. Made from the title when empty.')),
                  const SizedBox(height: 12),
                  TextField(controller: _text, minLines: 10, maxLines: 24, decoration: const InputDecoration(labelText: 'Page text', alignLabelWithHint: true)),
                  const SizedBox(height: 6),
                  Text('## Heading   ### Small heading   - bullet   1. numbered   **bold**   *italic*   [link text](https://...)\nLeave a blank line between paragraphs.', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                  SwitchListTile(contentPadding: EdgeInsets.zero, value: _published, onChanged: (v) => setState(() => _published = v), title: const Text('Published')),
                  const SizedBox(height: 8),
                  SizedBox(width: double.infinity, height: 50, child: FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving...' : 'Save page'))),
                ]),
        ),
      ]),
    );
  }
}

/// Gallery photos: upload several, caption, group by category, reorder, delete.
class MicrositeGalleryScreen extends ConsumerStatefulWidget {
  const MicrositeGalleryScreen({super.key});

  @override
  ConsumerState<MicrositeGalleryScreen> createState() => _MicrositeGalleryScreenState();
}

class _MicrositeGalleryScreenState extends ConsumerState<MicrositeGalleryScreen> {
  bool _loading = true, _uploading = false, _dirty = false, _saving = false;
  String? _error, _progress;
  List<Map<String, dynamic>> _imgs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'microsite/gallery') as Map);
      _imgs = _msList(d['images']);
      _dirty = false;
      _error = null;
    } catch (e) {
      _error = _msErr(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _upload() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true, allowMultiple: true);
    if (r == null || r.files.isEmpty) return;
    setState(() => _uploading = true);
    var ok = 0, fail = 0;
    for (var i = 0; i < r.files.length; i++) {
      final f = r.files[i];
      if (f.bytes == null) {
        fail++;
        continue;
      }
      if (mounted) setState(() => _progress = 'Uploading ${i + 1} of ${r.files.length}...');
      try {
        await ref.read(appProvider.notifier).authedUpload('microsite/gallery/upload', fileField: 'file', bytes: f.bytes!, filename: f.name);
        ok++;
      } catch (_) {
        fail++;
      }
    }
    await _load();
    if (mounted) {
      setState(() {
        _uploading = false;
        _progress = null;
      });
      _msSnack(context, fail == 0 ? '$ok photo${ok == 1 ? '' : 's'} added.' : '$ok added, $fail failed.');
    }
  }

  Future<void> _edit(Map<String, dynamic> p) async {
    final cap = TextEditingController(text: '${p['caption']}');
    final cat = TextEditingController(text: '${p['category']}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Photo details'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: cap, decoration: const InputDecoration(labelText: 'Caption')),
          const SizedBox(height: 10),
          TextField(controller: cat, decoration: const InputDecoration(labelText: 'Category', hintText: 'e.g. Sports, Events')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Done'))],
      ),
    );
    final a = cap.text.trim(), b = cat.text.trim();
    cap.dispose();
    cat.dispose();
    if (ok != true) return;
    setState(() {
      p['caption'] = a;
      p['category'] = b;
      _dirty = true;
    });
  }

  void _move(int i, int d) {
    final j = i + d;
    if (j < 0 || j >= _imgs.length) return;
    setState(() {
      final t = _imgs.removeAt(i);
      _imgs.insert(j, t);
      _dirty = true;
    });
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    if (!await _msConfirm(context, 'Delete this photo?', 'It will be removed from the gallery and the server.')) return;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'microsite/gallery/delete', body: {'id': p['id']});
      _imgs.removeWhere((x) => x['id'] == p['id']);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) _msSnack(context, _msErr(e, 'Could not delete.'));
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(appProvider.notifier).authed('POST', 'microsite/gallery/save', body: {
        'items': [for (var i = 0; i < _imgs.length; i++) {'id': _imgs[i]['id'], 'caption': _imgs[i]['caption'], 'category': _imgs[i]['category'], 'sort_order': i + 1}],
      });
      _dirty = false;
      if (mounted) _msSnack(context, 'Gallery details and ordering saved successfully.');
    } catch (e) {
      if (mounted) _msSnack(context, _msErr(e, 'Could not save.'));
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _msHeader(context, 'Website gallery', 'Photos shown on your public website', Icons.photo_library),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), children: [
                  SizedBox(width: double.infinity, height: 50, child: FilledButton.icon(onPressed: _uploading ? null : _upload, icon: const Icon(Icons.add_photo_alternate), label: Text(_progress ?? 'Add photos'))),
                  if (_uploading) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator()),
                  const SizedBox(height: 14),
                  if (_error != null) ErrorBox(_error!),
                  if (_imgs.isEmpty && _error == null) Padding(padding: const EdgeInsets.all(30), child: Center(child: Text('No photos yet.', style: TextStyle(color: cs.onSurfaceVariant)))),
                  for (var i = 0; i < _imgs.length; i++)
                    _msCard(context, onTap: () => _edit(_imgs[i]), [
                      _msPicture(_imgs[i]['url'] as String?, height: 170),
                      const SizedBox(height: 8),
                      Text('${_imgs[i]['caption']}'.isEmpty ? 'No caption' : '${_imgs[i]['caption']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      if ('${_imgs[i]['category']}'.isNotEmpty) Text('${_imgs[i]['category']}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        IconButton(visualDensity: VisualDensity.compact, onPressed: i == 0 ? null : () => _move(i, -1), icon: const Icon(Icons.arrow_upward, size: 20)),
                        IconButton(visualDensity: VisualDensity.compact, onPressed: i == _imgs.length - 1 ? null : () => _move(i, 1), icon: const Icon(Icons.arrow_downward, size: 20)),
                        IconButton(visualDensity: VisualDensity.compact, onPressed: () => _delete(_imgs[i]), icon: Icon(Icons.delete_outline, size: 20, color: Colors.red.shade700)),
                      ]),
                    ]),
                ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SizedBox(width: double.infinity, height: 50, child: FilledButton.icon(onPressed: (_dirty && !_saving) ? _save : null, icon: const Icon(Icons.save), label: Text(_saving ? 'Saving...' : 'Save captions and order'))),
          ),
        ),
      ]),
    );
  }
}

/// PWA (install-as-app) settings of the school website.
class PwaSettingsScreen extends ConsumerStatefulWidget {
  const PwaSettingsScreen({super.key});

  @override
  ConsumerState<PwaSettingsScreen> createState() => _PwaSettingsScreenState();
}

class _PwaSettingsScreenState extends ConsumerState<PwaSettingsScreen> {
  bool _loading = true, _saving = false, _iconBusy = false, _enabled = true, _custom = false;
  String? _error, _iconUrl;
  final _name = TextEditingController();
  final _short = TextEditingController();
  final _offline = TextEditingController();
  final _delay = TextEditingController();
  final _again = TextEditingController();
  String _schoolName = '', _prefix = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _short.dispose();
    _offline.dispose();
    _delay.dispose();
    _again.dispose();
    super.dispose();
  }

  void _fill(Map<String, dynamic> d) {
    _enabled = d['enabled'] == true;
    _name.text = '${d['app_name']}';
    _short.text = '${d['short_name']}';
    _offline.text = '${d['offline_message']}';
    _delay.text = '${d['delay_seconds']}';
    _again.text = '${d['reappear_minutes']}';
    _iconUrl = d['icon_url'] as String?;
    _custom = d['custom_icon'] == true;
    _schoolName = '${d['school_name']}';
    _prefix = '${d['school_prefix']}';
  }

  Future<void> _load() async {
    try {
      _fill(Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'settings/pwa') as Map));
      _error = null;
    } catch (e) {
      _error = _msErr(e, 'Could not load. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      _fill(Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'settings/pwa', body: {
        'enabled': _enabled,
        'app_name': _name.text.trim(),
        'short_name': _short.text.trim(),
        'offline_message': _offline.text.trim(),
        'delay_seconds': int.tryParse(_delay.text.trim()) ?? 5,
        'reappear_minutes': int.tryParse(_again.text.trim()) ?? 1440,
      }) as Map));
      if (mounted) _msSnack(context, 'PWA Settings Saved!');
    } catch (e) {
      if (mounted) _msSnack(context, _msErr(e, 'Could not save.'));
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _icon() async {
    final f = await _msPickImage();
    if (f == null) return;
    setState(() => _iconBusy = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authedUpload('settings/pwa/icon', fileField: 'file', bytes: f.bytes!, filename: f.name) as Map);
      _iconUrl = d['icon_url'] as String?;
      _custom = true;
      if (mounted) _msSnack(context, 'App icon updated.');
    } catch (e) {
      if (mounted) _msSnack(context, _msErr(e, 'The icon could not be uploaded.'));
    }
    if (mounted) setState(() => _iconBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget num(TextEditingController c, String label) => TextField(controller: c, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: InputDecoration(labelText: label));
    return Scaffold(
      body: Column(children: [
        _msHeader(context, 'App install (PWA)', 'Let students and staff install the website as an app', Icons.phone_android),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                  if (_error != null) ErrorBox(_error!),
                  SwitchListTile(
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                    title: const Text('Enable mobile app', style: TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: const Text('Allow students and staff to install the app.'),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: _name, decoration: InputDecoration(labelText: 'App name', hintText: _schoolName, helperText: 'Leave empty to use the school name')),
                  const SizedBox(height: 12),
                  TextField(controller: _short, decoration: InputDecoration(labelText: 'Short name', hintText: _prefix, helperText: 'Leave empty to use the school prefix (shown under the icon)')),
                  const SizedBox(height: 16),
                  _msCard(context, [
                    const Text('App icon', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Row(children: [
                      SizedBox(width: 84, height: 84, child: _msPicture(_iconUrl, height: 84)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_custom ? 'Using a custom app icon' : 'Using the school logo (default)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary)),
                          const SizedBox(height: 4),
                          Text('Recommended: a 512 x 512 PNG.', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                          const SizedBox(height: 6),
                          OutlinedButton.icon(onPressed: _iconBusy ? null : _icon, icon: const Icon(Icons.upload), label: Text(_iconBusy ? 'Uploading...' : 'Choose icon')),
                        ]),
                      ),
                    ]),
                  ]),
                  TextField(controller: _offline, minLines: 2, maxLines: 3, decoration: const InputDecoration(labelText: 'Offline message')),
                  const SizedBox(height: 12),
                  Row(children: [Expanded(child: num(_delay, 'Popup delay (seconds)')), const SizedBox(width: 12), Expanded(child: num(_again, 'Hide if dismissed (minutes)'))]),
                  const SizedBox(height: 18),
                  SizedBox(width: double.infinity, height: 50, child: FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save), label: Text(_saving ? 'Saving...' : 'Save configuration'))),
                ]),
        ),
      ]),
    );
  }
}
