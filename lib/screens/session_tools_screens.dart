import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'campus_widgets.dart' show campusMsg;
import 'rk_kit.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) => ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
int _i(dynamic v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

/// Shared plumbing for the three repair tools: load, post, snackbars, a busy flag.
abstract class _ToolState<T extends ConsumerStatefulWidget> extends ConsumerState<T> {
  bool loading = true, busy = false, backup = false;
  String? error;

  AppController get ctrl => ref.read(appProvider.notifier);

  void say(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> load();

  Future<Map<String, dynamic>?> post(String path, Map<String, dynamic> body, String fallback) async {
    setState(() => busy = true);
    Map<String, dynamic>? out;
    try {
      final r = await ctrl.authed('POST', path, body: body);
      out = r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
      if (out['message'] != null) say('${out['message']}');
    } catch (e) {
      say(campusMsg(e, fallback));
    }
    if (mounted) setState(() => busy = false);
    return out;
  }

  Widget page(String title, String subtitle, List<Widget> children) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(padding: EdgeInsets.zero, children: [
          RkHeader(title, subtitle: subtitle),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: loading
                ? const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                : error != null
                    ? ErrorBox(error!)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ]),
      ),
    );
  }

  Widget backupBox() => CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: backup,
        onChanged: (v) => setState(() => backup = v ?? false),
        title: const Text('I have taken a fresh backup of the live database just now.'),
      );

  Widget historyList(List<Map<String, dynamic>> hist, String Function(Map<String, dynamic>) title, void Function(Map<String, dynamic>) undo) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    if (hist.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 20),
      const RkSection('Earlier batches'),
      for (final b in hist)
        RkCard(
          margin: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            RkTile(Icons.history, color: accentAt(1)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title(b), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text('${b['at']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
            TextButton(onPressed: busy ? null : () => undo(b), child: const Text('Undo')),
          ]),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
/// Give the current session a class for every student, copied from an earlier session (website manage-students/carry_to_session.php).
class CarrySessionScreen extends ConsumerStatefulWidget {
  const CarrySessionScreen({super.key});

  @override
  ConsumerState<CarrySessionScreen> createState() => _CarrySessionScreenState();
}

class _CarrySessionScreenState extends _ToolState<CarrySessionScreen> {
  Map<String, dynamic> _d = {};
  int? _from;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<void> load() async {
    setState(() {
      loading = _d.isEmpty;
      error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await ctrl.authed('GET', 'sessions/carry', query: {if (_from != null) 'from': '$_from'}) as Map);
      _from = _i(_d['from']) == 0 ? null : _i(_d['from']);
    } catch (e) {
      error = campusMsg(e, 'Could not load. Check your connection.');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _apply() async {
    final ok = await rkConfirm(context,
        title: 'Copy classes into ${(_d['current'] as Map)['name']}?',
        text: 'Every student who has a class in the chosen session, and none yet in this one, gets that class. Nothing existing is changed. You can undo it below.',
        action: 'Copy',
        icon: Icons.copy_all);
    if (!ok) return;
    final r = await post('sessions/carry', {'from': _from, 'backup': true}, 'Could not copy the classes.');
    if (r != null) {
      backup = false;
      await load();
    }
  }

  Future<void> _undo(Map<String, dynamic> b) async {
    final ok = await rkConfirm(context, title: 'Undo this copy?', text: 'The rows it added are removed again (only those not changed since).', action: 'Undo', icon: Icons.undo);
    if (ok && await post('sessions/carry/undo', {'batch': b['batch']}, 'Could not undo.') != null) await load();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final cur = _d['current'] is Map ? Map<String, dynamic>.from(_d['current'] as Map) : <String, dynamic>{};
    final sessions = _maps(_d['sessions']).where((s) => _i(s['id']) != _i(cur['id'])).toList();
    final plan = _d['plan'] is Map ? Map<String, dynamic>.from(_d['plan'] as Map) : <String, dynamic>{};
    final problems = ((plan['problems'] as List?) ?? const []).map((e) => '$e').toList();
    final by = _maps(plan['by_class']);
    final toAdd = _i(plan['to_add']);
    return page('Carry to session', 'Give this session a class for every student', [
      RkInfo('A session created by moving a term has no class lists, so every class looks empty. This copies each student\'s class from an earlier session into ${cur['name'] ?? 'the current session'}. It only adds missing rows.', icon: Icons.info_outline),
      const SizedBox(height: 14),
      DropdownButtonFormField<int>(
        value: sessions.any((s) => _i(s['id']) == _from) ? _from : null,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Copy from session'),
        items: [for (final s in sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}  (${s['rows']} class rows)'))],
        onChanged: (v) {
          _from = v;
          backup = false;
          load();
        },
      ),
      for (final p in problems) Padding(padding: const EdgeInsets.only(top: 10), child: ErrorBox(p)),
      if (_from != null && problems.isEmpty) ...[
        const SizedBox(height: 14),
        RkCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$toAdd student(s) will get a class', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            if (_i(plan['already']) > 0) Text('${plan['already']} already have one and are left alone.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            for (final c in by)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('${c['class']}'),
                  Text('${c['active']} active${_i(c['other']) > 0 ? ', ${c['other']} other' : ''}', style: t.bodySmall),
                ]),
              ),
          ]),
        ),
        if (toAdd > 0) ...[
          const SizedBox(height: 8),
          backupBox(),
          RkButton('Copy classes', icon: Icons.copy_all, busy: busy, onPressed: backup && !busy ? _apply : null),
        ] else
          const Padding(padding: EdgeInsets.only(top: 10), child: RkInfo('Nothing to add. Every student already has a class in this session.', icon: Icons.check_circle_outline)),
      ],
      historyList(_maps(_d['history']), (b) => '${b['n']} students into ${b['session']}', _undo),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
/// Make this term's scores follow students who were split into a new class (website manage-students/move_term_scores.php).
class MoveTermScoresScreen extends ConsumerStatefulWidget {
  const MoveTermScoresScreen({super.key});

  @override
  ConsumerState<MoveTermScoresScreen> createState() => _MoveTermScoresScreenState();
}

class _MoveTermScoresScreenState extends _ToolState<MoveTermScoresScreen> {
  Map<String, dynamic> _d = {};
  int? _cur, _src;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<void> load() async {
    setState(() {
      loading = _d.isEmpty;
      error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await ctrl.authed('GET', 'scores/move-term', query: {if (_cur != null && _src != null) ...{'cur': '$_cur', 'src': '$_src'}}) as Map);
    } catch (e) {
      error = campusMsg(e, 'Could not load. Check your connection.');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _run(String action) async {
    final move = action == 'move';
    final ok = await rkConfirm(context,
        title: move ? 'Move these scores?' : 'Fill empty marks?',
        text: move
            ? 'This term\'s scores of these students are attached to the new class\'s subjects. No mark is changed. You can undo it below.'
            : 'Marks that exist under the old class and are empty in the new class are copied across. Existing marks are never overwritten. You can undo it below.',
        action: move ? 'Move' : 'Fill',
        icon: Icons.swap_horiz);
    if (!ok) return;
    final r = await post('scores/move-term', {'cur': _cur, 'src': _src, 'action': action, 'backup': true}, 'Could not complete this.');
    if (r != null) {
      backup = false;
      await load();
    }
  }

  Future<void> _undo(Map<String, dynamic> b) async {
    final ok = await rkConfirm(context, title: 'Undo this batch?', text: 'Only rows still as the tool left them are put back.', action: 'Undo', icon: Icons.undo);
    if (ok && await post('scores/move-term/undo', {'batch': b['batch']}, 'Could not undo.') != null) await load();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final pairs = _maps(_d['pairs']);
    final rv = _d['review'] is Map ? Map<String, dynamic>.from(_d['review'] as Map) : null;
    return page('Move term scores', '${_d['term'] ?? ''}  |  ${_d['session'] ?? ''}', [
      const RkInfo('Use this when a class was split or students changed class in the middle of the term and their scores still sit under the old class\'s subjects. Only this session and term. Marks are never changed.', icon: Icons.info_outline),
      const SizedBox(height: 14),
      if (pairs.isEmpty) const RkEmpty('No scores are out of place this term.', icon: Icons.check_circle_outline),
      for (final p in pairs)
        RkCard(
          margin: const EdgeInsets.only(bottom: 10),
          onTap: () {
            _cur = _i(p['cur']);
            _src = _i(p['src']);
            backup = false;
            load();
          },
          child: Row(children: [
            RkTile(Icons.swap_horiz, color: accentAt(_i(p['cur']))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${p['src_name']}  to  ${p['cur_name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text('${p['students']} students, ${p['scores']} scores under the old class', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      if (rv != null) ...[
        const SizedBox(height: 6),
        const RkSection('Preview'),
        RkCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${rv['src_name']}  to  ${rv['cur_name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              RkPill('${rv['ok']} can move', Colors.green),
              if (_i(rv['clash']) > 0) RkPill('${rv['clash']} already in new class', Colors.orange),
              if (_i(rv['noteacher']) > 0) RkPill('${rv['noteacher']} subject has no teacher', cs.error),
              if (_i(rv['nomatch']) > 0) RkPill('${rv['nomatch']} no matching subject', cs.error),
            ]),
            const SizedBox(height: 10),
            for (final m in _maps(rv['maps']))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Expanded(child: Text('${m['name']}', overflow: TextOverflow.ellipsis)),
                  Text(m['status'] == 'ok' ? '${m['rows']} to ${m['dest']}' : (m['status'] == 'noteacher' ? 'needs a teacher' : 'no such subject'), style: t.bodySmall),
                ]),
              ),
            const SizedBox(height: 6),
            Text('${_maps(rv['students']).length} students involved', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            if (_i(rv['fills']) > 0 || _i(rv['conflict_count']) > 0) ...[
              const Divider(height: 22),
              Text('Where the new class already has an entry: ${rv['fills']} empty mark(s) can be filled from the old one (${rv['fill_students']} students). ${rv['conflict_count']} mark(s) differ and are left alone.', style: t.bodySmall),
            ],
          ]),
        ),
        if (_i(rv['ok']) > 0 || _i(rv['fills']) > 0) ...[
          const SizedBox(height: 8),
          backupBox(),
          if (_i(rv['ok']) > 0) RkButton('Move ${rv['ok']} scores', icon: Icons.swap_horiz, busy: busy, onPressed: backup && !busy ? () => _run('move') : null),
          if (_i(rv['ok']) > 0 && _i(rv['fills']) > 0) const SizedBox(height: 8),
          if (_i(rv['fills']) > 0)
            OutlinedButton.icon(onPressed: backup && !busy ? () => _run('fill') : null, icon: const Icon(Icons.edit_note), label: Text('Fill ${rv['fills']} empty marks')),
        ],
      ],
      historyList(_maps(_d['history']), (b) => '${b['kind'] == 'fill' ? 'Filled marks' : 'Moved scores'}: ${b['n']}', _undo),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
/// Move one term, with everything recorded under it, into another session (website admin/move_term_session.php).
class MoveTermSessionScreen extends ConsumerStatefulWidget {
  const MoveTermSessionScreen({super.key});

  @override
  ConsumerState<MoveTermSessionScreen> createState() => _MoveTermSessionScreenState();
}

class _MoveTermSessionScreenState extends _ToolState<MoveTermSessionScreen> {
  List<Map<String, dynamic>> _terms = [];
  int? _term;
  final _name = TextEditingController(), _start = TextEditingController(), _end = TextEditingController(), _confirm = TextEditingController();
  bool _makeCurrent = false, _addTerms = true;
  Map<String, dynamic>? _preview;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _name.dispose();
    _start.dispose();
    _end.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ctrl.authed('GET', 'sessions/move-term') as Map);
      _terms = _maps(d['terms']);
      if (_term == null && d['suggest'] is Map) {
        final s = Map<String, dynamic>.from(d['suggest'] as Map);
        _term = _i(s['term_id']);
        _name.text = '${s['name']}';
        _start.text = '${s['start']}';
        _end.text = '${s['end']}';
      }
    } catch (e) {
      error = campusMsg(e, 'Could not load. Check your connection.');
    }
    if (mounted) setState(() => loading = false);
  }

  Map<String, dynamic> _body() => {'term_id': _term, 'session_name': _name.text.trim(), 'session_start': _start.text.trim(), 'session_end': _end.text.trim()};

  Future<void> _pick(TextEditingController c) async {
    final init = DateTime.tryParse(c.text) ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d != null) setState(() => c.text = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
  }

  Future<void> _doPreview() async {
    if (_term == null) return say('Choose a term.');
    setState(() => busy = true);
    try {
      _preview = Map<String, dynamic>.from(await ctrl.authed('POST', 'sessions/move-term/preview', body: _body()) as Map);
      _confirm.clear();
    } catch (e) {
      _preview = null;
      say(campusMsg(e, 'Could not preview.'));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _apply() async {
    final r = await post('sessions/move-term', {..._body(), 'make_current': _makeCurrent, 'add_terms': _addTerms, 'confirm': _confirm.text.trim()}, 'The move could not be done.');
    if (r == null || !mounted) return;
    final sql = ((r['undo_sql'] as List?) ?? const []).map((e) => '$e').join('\n');
    _preview = null;
    await load();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Term moved'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['message']}'),
            const SizedBox(height: 12),
            const Text('There is no automatic undo. If you ever need to put it back, these are the exact statements:', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            SelectableText(sql, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: sql)), child: const Text('Copy')),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final rows = _maps(_preview?['rows']);
    return page('Move term to session', 'Fix a term that sits in the wrong session', [
      const RkInfo('Use this when a new year\'s term was typed over last year\'s dates instead of creating a new session. The term, with all its scores, payments and records, moves to the session you choose. Nothing is deleted.', icon: Icons.info_outline),
      const SizedBox(height: 14),
      DropdownButtonFormField<int>(
        value: _terms.any((x) => _i(x['id']) == _term) ? _term : null,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Term to move'),
        items: [for (final x in _terms) DropdownMenuItem(value: _i(x['id']), child: Text('${x['name']}  |  ${x['session']}  (${x['start']} to ${x['end']})', overflow: TextOverflow.ellipsis))],
        onChanged: (v) => setState(() {
          _term = v;
          _preview = null;
        }),
      ),
      const SizedBox(height: 12),
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'New session name (for example 2026/2027)'), onChanged: (_) => _preview = null),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(controller: _start, readOnly: true, onTap: () => _pick(_start), decoration: const InputDecoration(labelText: 'Session start', suffixIcon: Icon(Icons.event)))),
        const SizedBox(width: 10),
        Expanded(child: TextField(controller: _end, readOnly: true, onTap: () => _pick(_end), decoration: const InputDecoration(labelText: 'Session end', suffixIcon: Icon(Icons.event)))),
      ]),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: _addTerms, onChanged: (v) => setState(() => _addTerms = v), title: const Text('Add the session\'s other terms or months'), subtitle: const Text('Only when the session is new')),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: _makeCurrent, onChanged: (v) => setState(() => _makeCurrent = v), title: const Text('Make it the current session and term')),
      const SizedBox(height: 6),
      RkButton('Preview', icon: Icons.visibility_outlined, busy: busy && _preview == null, onPressed: busy ? null : _doPreview),
      if (_preview != null) ...[
        const SizedBox(height: 16),
        RkCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_preview!['term']} moves from ${_preview!['from_session']} to ${_preview!['to_session']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            Text(_preview!['creates_session'] == true ? 'The session will be created.' : 'The existing session will be used.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            if (rows.isEmpty) const Text('No records are recorded under this term.'),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Expanded(child: Text('${r['table']}', overflow: TextOverflow.ellipsis)), Text('${r['n']}', style: const TextStyle(fontWeight: FontWeight.w800))]),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        TextField(controller: _confirm, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Type MOVE to confirm')),
        const SizedBox(height: 10),
        RkButton('Move the term', icon: Icons.drive_file_move_outline, busy: busy, onPressed: _confirm.text.trim() == 'MOVE' && !busy ? _apply : null),
      ],
    ]);
  }
}
