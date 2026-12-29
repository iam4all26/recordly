import 'dart:convert' show base64Decode;
import 'dart:io' show File;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../core/state.dart';
import 'campus_widgets.dart' show campusMsg;
import 'rk_kit.dart';
import 'widgets.dart';

// Teachers write exam questions (one by one or in bulk) and send them to the admin; only approved questions reach the question bank.
// Website: academics/question_submit.php and academics/question_review.php.

Map<String, dynamic> _m(dynamic v) => Map<String, dynamic>.from(v as Map);
List<Map<String, dynamic>> _l(dynamic v) => ((v as List?) ?? const []).map((e) => _m(e)).toList();

const _statusLabel = {'draft': 'Draft', 'pending': 'Waiting for review', 'approved': 'Approved', 'rejected': 'Rejected'};
int _statusAccent(String s) => s == 'approved' ? 1 : (s == 'rejected' ? 2 : (s == 'pending' ? 3 : 0));

void _snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

Widget _batchCard(BuildContext context, Map<String, dynamic> b, VoidCallback onTap, {bool showTeacher = false}) {
  final t = Theme.of(context).textTheme;
  final cs = Theme.of(context).colorScheme;
  final title = '${b['title'] ?? ''}'.isEmpty ? '' : ' : ${b['title']}';
  return RkCard(
    margin: const EdgeInsets.only(bottom: 10),
    onTap: onTap,
    child: Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${b['class']} - ${b['subject']}$title', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('${b['count']} questions  |  ${b['session']}, ${b['term']}${showTeacher && '${b['teacher']}'.isNotEmpty ? '  |  ${b['teacher']}' : ''}',
              style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ]),
      ),
      const SizedBox(width: 8),
      RkPill(_statusLabel['${b['status']}'] ?? '${b['status']}', accentAt(_statusAccent('${b['status']}'))),
    ]),
  );
}

/// Teacher side: my batches, and start a new one.
class SubmitQuestionsScreen extends ConsumerStatefulWidget {
  const SubmitQuestionsScreen({super.key});

  @override
  ConsumerState<SubmitQuestionsScreen> createState() => _SubmitQuestionsState();
}

class _SubmitQuestionsState extends ConsumerState<SubmitQuestionsScreen> {
  bool _loading = true;
  String? _error;
  String _period = '';
  List<Map<String, dynamic>> _subjects = [], _batches = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(appProvider.notifier);
      final o = _m(await api.cachedGet('qbank/overview'));
      final l = _m(await api.cachedGet('qbank/submissions', query: {'mine': '1'}));
      _period = '${o['session']}, ${o['term']}';
      _subjects = _l(o['subjects']);
      _batches = _l(l['items']);
    } catch (e) {
      _error = campusMsg(e, 'Could not load your question batches.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QbBatchScreen(id: id)));
    if (mounted) _load();
  }

  Future<void> _create() async {
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _NewBatchSheet(subjects: _subjects),
    );
    if (r == null) return;
    try {
      final res = _m(await ref.read(appProvider.notifier).authed('POST', 'qbank/submissions', body: r));
      if (mounted) await _open((res['id'] as num).toInt());
    } catch (e) {
      if (mounted) _snack(context, campusMsg(e, 'Could not start the batch.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          const RkHeader('Submit questions', subtitle: 'Write questions and send them to the admin'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_period.trim() != ',') Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('Tied to $_period', style: Theme.of(context).textTheme.bodySmall)),
              RkButton('Start a new batch', icon: Icons.add, onPressed: _loading || _subjects.isEmpty ? null : _create),
              if (!_loading && _subjects.isEmpty && _error == null)
                const Padding(padding: EdgeInsets.only(top: 10), child: Text('You have no subjects assigned yet.')),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(padding: EdgeInsets.only(top: 30), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                ErrorBox(_error!)
              else if (_batches.isEmpty)
                const RkEmpty('No batches yet.', icon: Icons.quiz)
              else
                for (final b in _batches) _batchCard(context, b, () => _open((b['id'] as num).toInt())),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _NewBatchSheet extends StatefulWidget {
  final List<Map<String, dynamic>> subjects;
  const _NewBatchSheet({required this.subjects});

  @override
  State<_NewBatchSheet> createState() => _NewBatchSheetState();
}

class _NewBatchSheetState extends State<_NewBatchSheet> {
  int? _subject;
  final _title = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const RkSheetTop(Icons.quiz, 'New batch'),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          value: _subject,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Class and subject'),
          items: [for (final s in widget.subjects) DropdownMenuItem<int>(value: (s['id'] as num).toInt(), child: Text('${s['class']} - ${s['name']}', overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => _subject = v),
        ),
        const SizedBox(height: 12),
        TextField(controller: _title, maxLength: 200, decoration: const InputDecoration(labelText: 'Title or topic (optional)')),
        const SizedBox(height: 8),
        RkButton('Start', icon: Icons.check, onPressed: _subject == null ? null : () => Navigator.pop(context, {'subject_id': _subject, 'title': _title.text.trim()})),
      ]),
    );
  }
}

/// Admin side: batches waiting for review, approved and rejected, plus the AI switch for teachers.
class ReviewQuestionsScreen extends ConsumerStatefulWidget {
  const ReviewQuestionsScreen({super.key});

  @override
  ConsumerState<ReviewQuestionsScreen> createState() => _ReviewQuestionsState();
}

class _ReviewQuestionsState extends ConsumerState<ReviewQuestionsScreen> {
  static const _tabs = ['pending', 'approved', 'rejected'];
  int _tab = 0;
  bool _loading = true, _teacherAi = true, _isAdmin = false;
  String? _error;
  int _pending = 0;
  List<Map<String, dynamic>> _batches = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(appProvider.notifier);
      final o = _m(await api.cachedGet('qbank/overview'));
      _teacherAi = o['allow_teacher_ai'] != false;
      _isAdmin = o['is_admin'] == true;
      _pending = (o['pending'] as num?)?.toInt() ?? 0;
      final l = _m(await api.cachedGet('qbank/submissions', query: {'status': _tabs[_tab]}));
      _batches = _l(l['items']);
    } catch (e) {
      _error = campusMsg(e, 'Could not load the questions.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _setAi(bool v) async {
    final old = _teacherAi;
    setState(() => _teacherAi = v);
    try {
      await ref.read(appProvider.notifier).authed('POST', 'qbank/settings', body: {'allow_teacher_ai': v});
    } catch (e) {
      if (mounted) {
        setState(() => _teacherAi = old);
        _snack(context, campusMsg(e, 'Could not save. Please try again.'));
      }
    }
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QbBatchScreen(id: id)));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          const RkHeader('Review questions', subtitle: 'Only approved questions reach the question bank'),
          RkPillTabs(
            labels: ['Waiting ($_pending)', 'Approved', 'Rejected'],
            index: _tab,
            onChanged: (i) {
              setState(() => _tab = i);
              _load();
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_isAdmin)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _teacherAi,
                onChanged: _loading ? null : _setAi,
                title: const Text('Teachers can use AI to make questions'),
                subtitle: const Text('When off, teachers write questions by hand. You always keep AI.'),
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(padding: EdgeInsets.only(top: 30), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                ErrorBox(_error!)
              else if (_batches.isEmpty)
                const RkEmpty('Nothing here.', icon: Icons.inbox)
              else
                for (final b in _batches) _batchCard(context, b, () => _open((b['id'] as num).toInt()), showTeacher: true),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// One batch: its questions, and what the viewer can do (teacher: add, bulk add, remove, submit; admin: edit, approve, reject).
class QbBatchScreen extends ConsumerStatefulWidget {
  final int id;
  const QbBatchScreen({super.key, required this.id});

  @override
  ConsumerState<QbBatchScreen> createState() => _QbBatchState();
}

class _QbBatchState extends ConsumerState<QbBatchScreen> {
  bool _loading = true, _busy = false, _isAdmin = false, _direct = false;
  String? _error;
  Map<String, dynamic> _b = {};
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(appProvider.notifier);
      final o = _m(await api.cachedGet('qbank/overview'));
      _isAdmin = o['is_admin'] == true;
      _direct = o['can_direct'] == true || _isAdmin;
      final r = _m(await api.cachedGet('qbank/submission', query: {'id': '${widget.id}'}));
      _b = _m(r['submission']);
      _items = _l(r['items']);
    } catch (e) {
      _error = campusMsg(e, 'Could not load this batch.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<bool> _post(String path, Map<String, dynamic> body, String fallback) async {
    setState(() => _busy = true);
    try {
      final res = await ref.read(appProvider.notifier).authed('POST', path, body: body);
      final msg = res is Map && res['message'] != null ? '${res['message']}' : '';
      if (msg.isNotEmpty && mounted) _snack(context, msg);
      if (mounted) await _load();
      if (mounted) setState(() => _busy = false);
      return true;
    } catch (e) {
      if (mounted) {
        _snack(context, campusMsg(e, fallback));
        setState(() => _busy = false);
      }
      return false;
    }
  }

  Future<void> _add() async {
    final r = await showAppSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, builder: (_) => const _ItemSheet(title: 'Add a question'));
    if (r == null) return;
    await _post('qbank/items', {'id': widget.id, 'act': 'add', ...r}, 'Could not add the question.');
  }

  Future<void> _edit(Map<String, dynamic> it) async {
    final r = await showAppSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, builder: (_) => _ItemSheet(title: 'Edit question', item: it));
    if (r == null) return;
    await _post('qbank/items', {'id': widget.id, 'act': 'save', 'item_id': it['id'], ...r}, 'Could not save the question.');
  }

  Future<void> _remove(Map<String, dynamic> it) async {
    final ok = await rkConfirm(context, title: 'Remove this question?', text: 'It will be taken out of this batch.', action: 'Remove', icon: Icons.delete_outline, danger: true);
    if (ok != true) return;
    await _post('qbank/items', {'id': widget.id, 'act': 'delete', 'item_id': it['id']}, 'Could not remove the question.');
  }

  Future<void> _bulk() async {
    final text = await showAppSheet<String>(context: context, isScrollControlled: true, builder: (_) => const _BulkSheet());
    if (text == null) return;
    setState(() => _busy = true);
    try {
      final res = _m(await ref.read(appProvider.notifier).authed('POST', 'qbank/items', body: {'id': widget.id, 'act': 'bulk', 'text': text}));
      final skipped = ((res['skipped'] as List?) ?? const []).map((e) => '$e').toList();
      if (mounted) {
        _snack(context, '${res['added']} added${skipped.isEmpty ? '' : ', ${skipped.length} line(s) skipped'}');
        if (skipped.isNotEmpty) {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Lines skipped'),
              content: SingleChildScrollView(child: Text(skipped.join('\n'))),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
            ),
          );
        }
      }
      if (mounted) await _load();
    } catch (e) {
      if (mounted) _snack(context, campusMsg(e, 'Could not add the questions.'));
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Reads an Excel, Word, CSV, JSON or text file on the server, shows what it found, and adds the good questions after the user agrees.
  Future<void> _sampleFile() async {
    const opts = [
      ['xlsx', 'Excel (.xlsx)'],
      ['docx', 'Word (.docx)'],
      ['csv', 'CSV (.csv)'],
      ['json', 'JSON (.json)'],
    ];
    final fmt = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(padding: EdgeInsets.all(16), child: Text('Download a sample file', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          for (final o in opts) ListTile(leading: const Icon(Icons.description_outlined), title: Text(o[1]), onTap: () => Navigator.pop(c, o[0])),
        ]),
      ),
    );
    if (fmt == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final d = _m(await ref.read(appProvider.notifier).authed('GET', 'qbank/template', query: {'format': fmt}));
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/${d['name']}');
      await f.writeAsBytes(base64Decode('${d['base64']}'));
      if (!mounted) return;
      final r = await OpenFilex.open(f.path);
      if (r.type != ResultType.done && mounted) _snack(context, 'No app on this phone can open that file type. Try another format.');
    } catch (e) {
      if (mounted) _snack(context, campusMsg(e, 'Could not download the sample file.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadFile() async {
    final pick = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx', 'docx', 'csv', 'json', 'txt'], withData: true);
    if (pick == null || pick.files.isEmpty) return;
    final f = pick.files.first;
    final bytes = f.bytes;
    if (bytes == null) {
      _snack(context, 'That file could not be read. Try another one.');
      return;
    }
    if (bytes.length > 5 * 1024 * 1024) {
      _snack(context, 'The file is too large. Use one under 5 MB.');
      return;
    }
    setState(() => _busy = true);
    try {
      final api = ref.read(appProvider.notifier);
      final pv = _m(await api.authedUpload('qbank/items', fileField: 'file', bytes: bytes, filename: f.name, fields: {'id': '${widget.id}', 'act': 'file', 'preview': '1'}));
      final read = (pv['read'] as num?)?.toInt() ?? 0;
      final skipped = ((pv['skipped'] as List?) ?? const []).map((e) => '$e').toList();
      final skippedCount = (pv['skipped_count'] as num?)?.toInt() ?? skipped.length;
      final over = (pv['over_limit'] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(read == 0 ? 'No questions found' : '$read question${read == 1 ? '' : 's'} found'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (over > 0) Text('$over will be left out: a batch holds at most 300 questions.\n'),
              if (skippedCount > 0) Text('$skippedCount row${skippedCount == 1 ? '' : 's'} cannot be used:\n${skipped.take(8).join('\n')}${skippedCount > 8 ? '\n...' : ''}'),
              if (read > 0 && skippedCount == 0 && over == 0) const Text('Every question was read correctly.'),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(read == 0 ? 'Close' : 'Cancel')),
            if (read > 0) FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Add $read')),
          ],
        ),
      );
      if (go == true) {
        final res = _m(await api.authedUpload('qbank/items', fileField: 'file', bytes: bytes, filename: f.name, fields: {'id': '${widget.id}', 'act': 'file', 'preview': '0'}));
        if (mounted) _snack(context, '${res['added'] ?? 0} added');
        if (mounted) await _load();
      }
    } catch (e) {
      if (mounted) _snack(context, campusMsg(e, 'Could not read the file.'));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _submit() async {
    final ok = await rkConfirm(context,
        title: _direct ? 'Add to the question bank?' : 'Send for review?',
        text: _direct ? 'These questions will be approved and saved into the question bank.' : 'You cannot change the questions while they wait for the admin.',
        action: _direct ? 'Add' : 'Send',
        icon: Icons.send);
    if (ok != true) return;
    await _post('qbank/submit', {'id': widget.id}, 'Could not send the batch.');
  }

  Future<void> _approve() async {
    final ok = await rkConfirm(context, title: 'Approve this batch?', text: 'The questions are saved into the question bank for their session and term.', action: 'Approve', icon: Icons.check_circle_outline);
    if (ok != true) return;
    await _post('qbank/review', {'id': widget.id, 'action': 'approve'}, 'Could not approve the batch.');
  }

  Future<void> _reject() async {
    final c = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject this batch'),
        content: TextField(controller: c, maxLength: 500, maxLines: 3, decoration: const InputDecoration(labelText: 'Reason for the teacher')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Reject')),
        ],
      ),
    );
    c.dispose();
    if (reason == null || reason.isEmpty) return;
    await _post('qbank/review', {'id': widget.id, 'action': 'reject', 'reason': reason}, 'Could not reject the batch.');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final editable = _b['editable'] == true;
    final adminEdit = _b['admin_can_edit'] == true;
    final status = '${_b['status'] ?? ''}';
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          RkHeader('${_b['subject'] ?? 'Questions'}', subtitle: '${_b['class'] ?? ''}'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_loading)
                const Padding(padding: EdgeInsets.only(top: 30), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                ErrorBox(_error!)
              else ...[
                RkCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${_b['session']}, ${_b['term']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                        Text('${_items.length} questions${'${_b['teacher'] ?? ''}'.isEmpty ? '' : '  |  ${_b['teacher']}'}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        if ('${_b['title'] ?? ''}'.isNotEmpty) Text('${_b['title']}', style: t.bodySmall),
                      ]),
                    ),
                    RkPill(_statusLabel[status] ?? status, accentAt(_statusAccent(status))),
                  ]),
                ),
                if (status == 'draft' && !_isAdmin)
                  const Padding(padding: EdgeInsets.only(bottom: 12), child: RkInfo('This is your draft. Every question you add is saved automatically, so you can leave and continue later. The admin only sees it after you press Submit for review.')),
                if (status == 'rejected' && '${_b['reject_reason'] ?? ''}'.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(bottom: 12), child: ErrorBox('Rejected: ${_b['reject_reason']}. Fix the batch and send it again.')),
                if (editable)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(children: [
                      Expanded(child: OutlinedButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add), label: const Text('Add question'))),
                      const SizedBox(width: 10),
                      Expanded(child: OutlinedButton.icon(onPressed: _busy ? null : _bulk, icon: const Icon(Icons.playlist_add), label: const Text('Bulk add'))),
                    ]),
                  ),
                if (editable)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                        onPressed: _busy ? null : _uploadFile,
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Upload a file (Excel, Word, CSV)'),
                      ),
                    ),
                  ),
                if (editable)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextButton.icon(onPressed: _busy ? null : _sampleFile, icon: const Icon(Icons.download_outlined), label: const Text('Download a sample file to see the format')),
                  ),
                if (_items.isEmpty) const RkEmpty('No questions yet.', icon: Icons.quiz),
                for (var i = 0; i < _items.length; i++) _itemCard(context, i, _items[i], editable, adminEdit),
                const SizedBox(height: 8),
                if (editable && _items.isNotEmpty) RkButton(_direct ? 'Add to question bank' : 'Submit for review', icon: Icons.send, busy: _busy, onPressed: _busy ? null : _submit),
                if (adminEdit)
                  Row(children: [
                    Expanded(child: RkButton('Approve', icon: Icons.check, busy: _busy, onPressed: _busy ? null : _approve)),
                    const SizedBox(width: 10),
                    Expanded(child: OutlinedButton.icon(onPressed: _busy ? null : _reject, icon: const Icon(Icons.close), label: const Text('Reject'))),
                  ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _itemCard(BuildContext context, int i, Map<String, dynamic> it, bool editable, bool adminEdit) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    Widget opt(String k, String key) => Text('$k. ${it[key]}',
        style: t.bodyMedium?.copyWith(fontWeight: it['answer'] == k ? FontWeight.w800 : FontWeight.w400, color: it['answer'] == k ? cs.primary : null));
    return RkCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text('${i + 1}. ${it['text']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
          if (adminEdit || editable) IconButton(visualDensity: VisualDensity.compact, onPressed: _busy ? null : () => _edit(it), icon: const Icon(Icons.edit, size: 20)),
          if (editable || adminEdit) IconButton(visualDensity: VisualDensity.compact, onPressed: _busy ? null : () => _remove(it), icon: Icon(Icons.delete_outline, size: 20, color: cs.error)),
        ]),
        const SizedBox(height: 6),
        if (_qKind(it) == 'typed')
          Text('Typed answer: ${'${it['c']}'.replaceAll('|', ' | ')}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.primary))
        else if (_qKind(it) == 'num')
          Text('Number: ${it['c']} (margin ${it['d']})', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.primary))
        else ...[
          opt('A', 'a'),
          opt('B', 'b'),
          if ('${it['c']}'.isNotEmpty) opt('C', 'c'),
          if ('${it['d']}'.isNotEmpty) opt('D', 'd'),
        ],
      ]),
    );
  }
}

/// What kind of question a stored bank item is: mcq, tf, typed (words) or num (number).
String _qKind(Map<String, dynamic> it) {
  if ('${it['a']}' == '#typed') return '${it['b']}' == 'num' ? 'num' : 'typed';
  if ('${it['c']}'.isEmpty && '${it['d']}'.isEmpty && '${it['a']}'.toLowerCase() == 'true') return 'tf';
  return 'mcq';
}

class _ItemSheet extends ConsumerStatefulWidget {
  final String title;
  final Map<String, dynamic>? item;
  const _ItemSheet({required this.title, this.item});

  @override
  ConsumerState<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<_ItemSheet> {
  late String _type = widget.item == null ? 'mcq' : _qKind(widget.item!);
  late final _q = TextEditingController(text: '${widget.item?['text'] ?? ''}');
  late final _a = TextEditingController(text: _type == 'mcq' ? '${widget.item?['a'] ?? ''}' : '');
  late final _b = TextEditingController(text: _type == 'mcq' ? '${widget.item?['b'] ?? ''}' : '');
  late final _c = TextEditingController(text: _type == 'mcq' ? '${widget.item?['c'] ?? ''}' : '');
  late final _d = TextEditingController(text: _type == 'mcq' ? '${widget.item?['d'] ?? ''}' : '');
  late final _typed = TextEditingController(text: _type == 'typed' ? '${widget.item?['c'] ?? ''}'.replaceAll('|', '\n') : '');
  late final _num = TextEditingController(text: _type == 'num' ? '${widget.item?['c'] ?? ''}' : '');
  late final _margin = TextEditingController(text: _type == 'num' ? '${widget.item?['d'] ?? ''}' : '');
  late String? _ans = (widget.item != null && _type == 'mcq') ? '${widget.item!['answer']}' : null;
  late String _tf = (widget.item != null && _type == 'tf' && '${widget.item!['answer']}' == 'B') ? 'False' : 'True';
  String? _error;

  @override
  void dispose() {
    for (final c in [_q, _a, _b, _c, _d, _typed, _num, _margin]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Lets the teacher pick a picture from the library; its code (for example [img:12]) is put into the question.
  Future<void> _pickPicture() async {
    List<Map<String, dynamic>> list = [];
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'cbt/images', query: {'q': ''});
      final raw = (d is Map && d['images'] is List) ? d['images'] as List : const [];
      list = [for (final e in raw) Map<String, dynamic>.from(e as Map)];
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load the pictures. Please try again.');
      return;
    }
    if (!mounted) return;
    final base = ref.read(appProvider).school?.apiBase ?? '';
    final token = ref.read(appProvider.notifier).debugToken;
    final code = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: list.isEmpty
              ? const Padding(padding: EdgeInsets.all(24), child: Text('No pictures yet. Upload them in the CBT hub under Question pictures.'))
              : ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
                  const Text('Choose a picture', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final it in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 56,
                          height: 56,
                          child: Image.network('${base}cbt/image?id=${it['id']}', headers: {'Authorization': 'Bearer ${token ?? ''}'}, fit: BoxFit.cover, errorBuilder: (c, e, s) => const Icon(Icons.broken_image_outlined)),
                        ),
                      ),
                      title: Text('${it['title']}'.isEmpty ? 'Picture' : '${it['title']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${it['token']}'),
                      onTap: () => Navigator.pop(c, '${it['token']}'),
                    ),
                ]),
        ),
      ),
    );
    if (code == null || !mounted) return;
    final sel = _q.selection;
    final at = (sel.isValid && sel.start >= 0) ? sel.start : _q.text.length;
    final t = _q.text;
    final ins = (at > 0 && !t.substring(0, at).endsWith(' ') && !t.substring(0, at).endsWith('\n') ? ' ' : '') + code + ' ';
    setState(() {
      _q.text = t.substring(0, at) + ins + t.substring(at);
      _q.selection = TextSelection.collapsed(offset: at + ins.length);
    });
  }

  void _save() {
    if (_q.text.trim().isEmpty) {
      setState(() => _error = 'Write the question.');
      return;
    }
    final body = <String, dynamic>{'question_text': _q.text.trim()};
    if (_type == 'mcq') {
      if ([_a, _b, _c, _d].any((c) => c.text.trim().isEmpty) || _ans == null) {
        setState(() => _error = 'The question, all four options and the correct answer are required.');
        return;
      }
      body.addAll({'option_a': _a.text.trim(), 'option_b': _b.text.trim(), 'option_c': _c.text.trim(), 'option_d': _d.text.trim(), 'correct_answer': _ans});
    } else if (_type == 'tf') {
      body.addAll({'option_a': 'True', 'option_b': 'False', 'option_c': '', 'option_d': '', 'correct_answer': _tf == 'False' ? 'B' : 'A'});
    } else if (_type == 'typed') {
      final acc = _typed.text.split(RegExp(r'[\r\n|]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      if (acc.isEmpty) {
        setState(() => _error = 'Write at least one accepted answer.');
        return;
      }
      body.addAll({'option_a': '', 'option_b': '', 'option_c': '', 'option_d': '', 'correct_answer': acc.join(' | ')});
    } else {
      final v = _num.text.trim();
      final m = _margin.text.trim();
      if (v.isEmpty) {
        setState(() => _error = 'Write the correct number.');
        return;
      }
      body.addAll({'option_a': '', 'option_b': '', 'option_c': '', 'option_d': '', 'correct_answer': 'num: $v${m.isEmpty ? '' : ' +- $m'}'});
    }
    Navigator.pop(context, body);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RkSheetTop(Icons.quiz, widget.title),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _type,
          decoration: const InputDecoration(labelText: 'Type'),
          items: const [
            DropdownMenuItem(value: 'mcq', child: Text('Multiple choice (A to D)')),
            DropdownMenuItem(value: 'tf', child: Text('True / False')),
            DropdownMenuItem(value: 'typed', child: Text('Typed answer (words)')),
            DropdownMenuItem(value: 'num', child: Text('Typed answer (number)')),
          ],
          onChanged: (v) => setState(() => _type = v ?? 'mcq'),
        ),
        const SizedBox(height: 10),
        TextField(controller: _q, maxLines: 3, decoration: const InputDecoration(labelText: 'Question')),
        Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _pickPicture, icon: const Icon(Icons.image_outlined, size: 18), label: const Text('Insert picture'))),
        if (_type == 'mcq') ...[
          const SizedBox(height: 4),
          TextField(controller: _a, decoration: const InputDecoration(labelText: 'Option A (text, or a picture code)')),
          const SizedBox(height: 10),
          TextField(controller: _b, decoration: const InputDecoration(labelText: 'Option B (text, or a picture code)')),
          const SizedBox(height: 10),
          TextField(controller: _c, decoration: const InputDecoration(labelText: 'Option C (text, or a picture code)')),
          const SizedBox(height: 10),
          TextField(controller: _d, decoration: const InputDecoration(labelText: 'Option D (text, or a picture code)')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _ans,
            decoration: const InputDecoration(labelText: 'Correct answer'),
            items: [for (final k in ['A', 'B', 'C', 'D']) DropdownMenuItem<String>(value: k, child: Text(k))],
            onChanged: (v) => setState(() => _ans = v),
          ),
        ],
        if (_type == 'tf')
          DropdownButtonFormField<String>(
            value: _tf,
            decoration: const InputDecoration(labelText: 'Correct answer'),
            items: const [DropdownMenuItem(value: 'True', child: Text('True')), DropdownMenuItem(value: 'False', child: Text('False'))],
            onChanged: (v) => setState(() => _tf = v ?? 'True'),
          ),
        if (_type == 'typed') TextField(controller: _typed, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Accepted answers, one per line', helperText: 'Capital letters, extra spaces and a full stop at the end are ignored.')),
        if (_type == 'num')
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: TextField(controller: _num, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Correct number'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _margin, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Margin'))),
          ]),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: ErrorBox(_error!)),
        const SizedBox(height: 12),
        RkButton('Save', icon: Icons.check, onPressed: _save),
      ]),
    );
  }
}

class _BulkSheet extends StatefulWidget {
  const _BulkSheet();

  @override
  State<_BulkSheet> createState() => _BulkSheetState();
}

class _BulkSheetState extends State<_BulkSheet> {
  final _t = TextEditingController();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const RkSheetTop(Icons.playlist_add, 'Bulk add'),
        const SizedBox(height: 8),
        Text('One question per line:\nquestion | A | B | C | D | answer\nA tab or a comma also works as the separator, so you can paste rows from a spreadsheet.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        TextField(
          controller: _t,
          minLines: 6,
          maxLines: 12,
          decoration: const InputDecoration(hintText: 'Which gas do plants take in? | Oxygen | Carbon dioxide | Nitrogen | Hydrogen | B'),
        ),
        const SizedBox(height: 12),
        RkButton('Add questions', icon: Icons.playlist_add, onPressed: () => Navigator.pop(context, _t.text)),
      ]),
    );
  }
}
