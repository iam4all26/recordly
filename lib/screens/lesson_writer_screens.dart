import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'lesson_media_screen.dart';
import 'lessons_screen.dart' show LessonMetaBox;
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

Color _stColor(BuildContext c, String? s) {
  switch (s) {
    case 'approved':
      return Colors.green.shade600;
    case 'pending':
      return Colors.orange.shade700;
    case 'rejected':
      return Colors.red.shade600;
    default:
      return Theme.of(c).colorScheme.outline;
  }
}

String _stLabel(String? s) {
  switch (s) {
    case 'approved':
      return 'Approved';
    case 'pending':
      return 'Waiting for review';
    case 'rejected':
      return 'Rejected';
    case 'draft':
      return 'Draft';
    default:
      return 'Not started';
  }
}

/// The scheme of work for the current term, with each topic's note status. Tap a topic to start or continue its lesson note.
class LessonPlannerScreen extends ConsumerStatefulWidget {
  final int classId;
  final int subjectId;
  const LessonPlannerScreen({super.key, required this.classId, required this.subjectId});
  @override
  ConsumerState<LessonPlannerScreen> createState() => _LessonPlannerScreenState();
}

class _LessonPlannerScreenState extends ConsumerState<LessonPlannerScreen> {
  List<Map<String, dynamic>> _items = [];
  String _termName = '';
  bool _loading = true;
  int? _starting;
  String? _error;
  bool _changed = false;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'lessons/scheme',
          query: {'class_id': widget.classId, 'subject_id': widget.subjectId}) as Map);
      _termName = '${d['term_name'] ?? ''}';
      _items = ((d['items'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open(Map<String, dynamic> it) async {
    setState(() => _starting = it['scheme_id'] as int);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'lessons/start', body: {'scheme_id': it['scheme_id']}) as Map);
      if (!mounted) return;
      final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LessonEditorScreen(topicId: d['topic_id'] as int)));
      if (saved == true) {
        _changed = true;
        await _load(quiet: true);
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (mounted) setState(() => _starting = null);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        body: Column(children: [
        RkHeader('Lesson planner', subtitle: _termName.isEmpty ? 'Pick a week to write its note' : _termName, trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.event_note_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            )),
        Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                : _items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: Text('There is no scheme of work for this class and subject in the current term yet. Add it under Classes, Scheme of work.', textAlign: TextAlign.center)),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final it = _items[i];
                            final st = it['status']?.toString();
                            return RkCard(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              margin: EdgeInsets.zero,
                              child: ListTile(
                                leading: CircleAvatar(child: Text('${it['week']}')),
                                title: Text(it['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text('Week ${it['week']}  |  ${_stLabel(st)}', style: TextStyle(color: _stColor(context, st))),
                                trailing: _starting == it['scheme_id']
                                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                    : Icon(st == null ? Icons.add_circle_outline : Icons.edit_outlined),
                                onTap: _starting != null ? null : () => _open(it),
                              ),
                            );
                          },
                        ),
                      ),
        ),
        ]),
      ),
    );
  }
}

/// Write or edit a lesson note as text. Teachers save a draft or submit it for review; the admin's notes are approved straight away.
class LessonEditorScreen extends ConsumerStatefulWidget {
  final int topicId;
  const LessonEditorScreen({super.key, required this.topicId});
  @override
  ConsumerState<LessonEditorScreen> createState() => _LessonEditorScreenState();
}

class _LessonEditorScreenState extends ConsumerState<LessonEditorScreen> {
  final _text = TextEditingController();
  Map<String, dynamic>? _topic;
  Map<String, dynamic>? _note;
  bool _isAdmin = false;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  bool _aiBusy = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'lessons/editor', query: {'topic_id': widget.topicId}) as Map);
      _topic = Map<String, dynamic>.from(d['topic'] as Map);
      _note = d['note'] == null ? null : Map<String, dynamic>.from(d['note'] as Map);
      _isAdmin = d['is_admin'] == true;
      _text.text = _note?['text']?.toString() ?? '';
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _save({required bool draft}) async {
    if (_text.text.trim().isEmpty) {
      _say('Write something first.');
      return;
    }
    setState(() => _saving = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'lessons/note/save',
          body: {'topic_id': widget.topicId, if (_note != null) 'note_id': _note!['id'], 'text': _text.text, 'draft': draft}) as Map);
      _say(_isAdmin ? 'Saved and approved.' : (draft ? 'Saved as draft.' : 'Submitted for review.'));
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      _say(e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _writeWithAi() async {
    if (_text.text.trim().isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace what you wrote?'),
          content: const Text('The AI note will replace the text in the box. You can still edit it before saving.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Replace')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _aiBusy = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'lessons/ai', body: {'topic_id': widget.topicId}) as Map);
      final txt = '${d['text'] ?? ''}'.trim();
      if (txt.isNotEmpty) {
        _text.text = txt;
        _dirty = true;
        _say('The AI note is ready. Read it, edit it, then save.');
      }
    } on ApiException catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Could not write the note. Please try again.');
    }
    if (mounted) setState(() => _aiBusy = false);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this version?'),
        content: const Text('The note will be removed. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _ctrl.authed('POST', 'lessons/note/delete', body: {'note_id': _note!['id']});
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      _say(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final editable = _note == null || _note!['editable'] == true;
    return Scaffold(
      body: Column(children: [
      RkHeader('Lesson note', subtitle: _topic == null ? 'Write or edit the note' : _topic!['title'].toString(),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (_topic != null)
              IconButton(
                tooltip: 'Videos and audio',
                color: Colors.white,
                icon: const Icon(Icons.video_library_outlined),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => LessonMediaScreen(topicId: widget.topicId, title: _topic!['title'].toString()))),
              ),
            if (_note != null) IconButton(tooltip: 'Delete this version', color: Colors.white, icon: const Icon(Icons.delete_outline), onPressed: _delete),
          ])),
      Expanded(
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
                  Text('Topic', style: t.bodySmall),
                  Text(_topic!['title'].toString(), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    LessonMetaBox(Icons.class_outlined, 'Class', '${_topic!['class'] ?? ''}'),
                    LessonMetaBox(Icons.event_note, 'Term', '${_topic!['term'] ?? ''}'),
                    LessonMetaBox(Icons.calendar_today, 'Week', '${_topic!['week'] ?? ''}'),
                    LessonMetaBox(Icons.menu_book_outlined, 'Subject', '${_topic!['subject'] ?? ''}'),
                  ]),
                  if (_note != null) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      Icon(Icons.circle, size: 10, color: _stColor(context, _note!['status']?.toString())),
                      const SizedBox(width: 6),
                      Text(_stLabel(_note!['status']?.toString()), style: t.bodyMedium),
                    ]),
                  ],
                  if (_note?['feedback'] != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: Colors.red.withOpacity(0.10),
                      child: Padding(padding: const EdgeInsets.all(12), child: Text('Reviewer feedback: ${_note!['feedback']}')),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (!editable)
                    ErrorBox(_note!['reason']?.toString() ?? 'This note can only be edited on the website.')
                  else ...[
                    OutlinedButton.icon(
                      onPressed: (_aiBusy || _saving) ? null : _writeWithAi,
                      icon: _aiBusy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
                      label: Text(_aiBusy ? 'Writing the note...' : 'Write with AI'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _text,
                      minLines: 12,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => _dirty = true,
                      decoration: const InputDecoration(alignLabelWithHint: true, labelText: 'Lesson note', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 8),
                    Text('Formatting: start a line with # for a heading, with - for bullets, with 1. for numbers. Leave a blank line between paragraphs. **bold** makes text bold. Pictures and tables are added on the website.', style: t.bodySmall),
                    const SizedBox(height: 16),
                    if (_isAdmin)
                      FilledButton.icon(onPressed: _saving ? null : () => _save(draft: false), icon: const Icon(Icons.check), label: const Text('Save and approve'))
                    else ...[
                      FilledButton.icon(onPressed: _saving ? null : () => _save(draft: false), icon: const Icon(Icons.send), label: const Text('Submit for review')),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(onPressed: _saving ? null : () => _save(draft: true), icon: const Icon(Icons.save_outlined), label: const Text('Save as draft')),
                    ],
                  ],
                ]),
      ),
      ]),
    );
  }
}
