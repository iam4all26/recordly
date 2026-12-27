import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../screens/rk_kit.dart' show RkCard, RkPill, RkEmpty;
import '../screens/widgets.dart';

/// Live view of one CBT exam for the admin: who started, how far they are, warnings, time left, and what to do about it.
class CbtMonitorScreen extends ConsumerStatefulWidget {
  final int examId;
  final String title;
  const CbtMonitorScreen({super.key, required this.examId, required this.title});
  @override
  ConsumerState<CbtMonitorScreen> createState() => _CbtMonitorScreenState();
}

class _CbtMonitorScreenState extends ConsumerState<CbtMonitorScreen> {
  Map<String, dynamic> _exam = {};
  Map<String, dynamic> _sum = {};
  String _code = '';
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  Timer? _timer;
  final Stopwatch _age = Stopwatch();
  int _busyId = -1;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'cbt/monitor', query: {'exam_id': widget.examId}) as Map);
      if (!mounted) return;
      setState(() {
        _exam = Map<String, dynamic>.from(d['exam'] as Map);
        _sum = Map<String, dynamic>.from(d['summary'] as Map);
        _code = '${_exam['code'] ?? ''}';
        _rows = ((d['students'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loading = false;
        _error = null;
        _age
          ..reset()
          ..start();
      });
    } catch (e) {
      if (!mounted) return;
      if (!quiet || _rows.isEmpty) {
        setState(() {
          _error = e is ApiException ? e.message : 'Could not load. Check your connection.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _act(String action, {int studentId = 0, int minutes = 5, String reason = ''}) async {
    setState(() => _busyId = studentId);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'cbt/monitor/action',
          body: {'exam_id': widget.examId, 'student_id': studentId, 'action': action, 'minutes': minutes, if (reason.isNotEmpty) 'reason': reason}) as Map);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${d['message']}')));
      await _load(quiet: true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not do that. Try again.')));
    } finally {
      if (mounted) setState(() => _busyId = -1);
    }
  }

  /// Asks why (the reason is kept in the CBT activity log). Returns null when cancelled.
  Future<String?> _askReason(String title, String body) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(title),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(body),
            const SizedBox(height: 12),
            TextField(controller: c, autofocus: true, maxLength: 120, onChanged: (_) => set(() {}), decoration: const InputDecoration(labelText: 'Reason (required)', border: OutlineInputBorder())),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            FilledButton(onPressed: c.text.trim().length < 5 ? null : () => Navigator.pop(d, c.text.trim()), child: const Text('Start over')),
          ],
        ),
      ),
    );
    return r;
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    );
    return r == true;
  }

  Future<int?> _pickMinutes(String title, List<int> options) {
    return showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in options) ActionChip(label: Text('$m min'), onPressed: () => Navigator.pop(c, m)),
            ]),
          ]),
        ),
      ),
    );
  }

  Future<void> _newCode() async {
    if (await _confirm('Make a new code?', 'Students who already started can carry on. Anyone who has not started needs the new code.', 'New code')) await _act('new_code');
  }

  Future<void> _addForAll() async {
    final m = await _pickMinutes('Add time for everyone still writing', const [5, 10, 15, 20, 30]);
    if (m != null) await _act('extend', minutes: m);
  }

  void _student(Map<String, dynamic> s) {
    final id = (s['id'] as num).toInt();
    final status = '${s['status']}';
    if (status == 'not_started') return;
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text('Answered ${s['answered']} of ${s['total']}  |  Warnings ${s['warnings']}')),
          if (status == 'ongoing') ...[
            ListTile(
              leading: const Icon(Icons.more_time),
              title: const Text('Add time'),
              onTap: () async {
                Navigator.pop(c);
                final m = await _pickMinutes('Add time for ${s['name']}', const [5, 10, 15, 20, 30]);
                if (m != null) await _act('extend', studentId: id, minutes: m);
              },
            ),
            ListTile(
              leading: const Icon(Icons.stop_circle_outlined),
              title: const Text('Submit now'),
              onTap: () async {
                Navigator.pop(c);
                if (await _confirm('Submit for ${s['name']}?', 'The exam ends now and the score is recorded.', 'Submit')) await _act('submit', studentId: id);
              },
            ),
          ],
          if (status == 'completed')
            ListTile(
              leading: const Icon(Icons.lock_open),
              title: const Text('Let the student continue'),
              subtitle: const Text('Keeps their answers, clears warnings'),
              onTap: () async {
                Navigator.pop(c);
                final m = await _pickMinutes('Time left for ${s['name']}', const [5, 10, 15, 20, 30]);
                if (m != null) await _act('reopen', studentId: id, minutes: m);
              },
            ),
          if ('${s['device']}'.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.phonelink_erase),
              title: const Text('Release device'),
              subtitle: Text('Held by ${s['device']}. Frees the exam so another device can open it'),
              onTap: () async {
                Navigator.pop(c);
                if (await _confirm('Release ${s['name']}?', 'The exam is freed from ${s['device']}. The student can open it again on another device (or the same one) with the exam code.', 'Release')) await _act('release', studentId: id);
              },
            ),
          ListTile(
            leading: Icon(Icons.restart_alt, color: Colors.red.shade700),
            title: Text('Start over', style: TextStyle(color: Colors.red.shade700)),
            subtitle: const Text('Deletes their answers; they begin again'),
            onTap: () async {
              Navigator.pop(c);
              final why = await _askReason('Start over for ${s['name']}?', 'Their answers are deleted and they can begin the exam again from the start. This is recorded with your name.');
              if (why != null) await _act('reset', studentId: id, reason: why);
            },
          ),
        ]),
      ),
    );
  }

  String _clock(int s) {
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
    final mm = m.toString().padLeft(2, '0'), ss = x.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  String _endedBy(String v) {
    switch (v) {
      case 'student':
        return 'Submitted by student';
      case 'time':
        return 'Time ran out';
      case 'warnings':
        return 'Too many warnings';
      case 'admin':
        return 'Submitted by admin';
      default:
        return 'Submitted';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final maxW = (_exam['max_warnings'] as num?)?.toInt() ?? 3;
    return Scaffold(
      body: Column(children: [
        CurvedHeader(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
          curve: 24,
          child: SafeArea(
            bottom: false,
            child: Padding(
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
                    const Text('Exam monitor', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                    Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
                IconButton(tooltip: 'Add time for everyone', onPressed: _loading ? null : _addForAll, icon: const Icon(Icons.more_time, color: Colors.white)),
                IconButton(tooltip: 'Refresh', onPressed: () => _load(), icon: const Icon(Icons.refresh, color: Colors.white)),
              ]),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_loading)
            const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
          else if (_error != null) ...[
            ErrorBox(_error!),
            TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          ] else ...[
            Row(children: [
              Expanded(child: _stat('Writing', '${_sum['ongoing'] ?? 0}', Colors.orange.shade800)),
              const SizedBox(width: 8),
              Expanded(child: _stat('Submitted', '${_sum['completed'] ?? 0}', Colors.green.shade700)),
              const SizedBox(width: 8),
              Expanded(child: _stat('Not started', '${_sum['not_started'] ?? 0}', cs.outline)),
            ]),
            const SizedBox(height: 10),
            RkCard(
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Exam code (read it out in the hall)', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    Text(_code, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 4)),
                  ]),
                ),
                IconButton(
                  tooltip: 'Copy',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _code));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copied')));
                  },
                  icon: const Icon(Icons.copy),
                ),
                TextButton(onPressed: _newCode, child: const Text('New code')),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('${_exam['class']}  |  ${_exam['duration']} minutes  |  updates every 10 seconds', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ),
            if (_rows.isEmpty)
              const RkEmpty('There are no active students in this class.', icon: Icons.groups_outlined)
            else
              for (final s in _rows) _row(s, cs, t, maxW),
          ],
        ]),
      ),
        ),
      ]),
    );
  }

  Widget _stat(String label, String value, Color c) => RkCard(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(children: [
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c)),
          Text(label, style: const TextStyle(fontSize: 12)),
        ]),
      );

  Widget _row(Map<String, dynamic> s, ColorScheme cs, TextTheme t, int maxW) {
    final status = '${s['status']}';
    final answered = (s['answered'] as num).toInt();
    final total = (s['total'] as num).toInt();
    final warn = (s['warnings'] as num).toInt();
    final id = (s['id'] as num).toInt();
    int? left;
    if (s['remaining_seconds'] != null) left = ((s['remaining_seconds'] as num).toInt() - _age.elapsed.inSeconds).clamp(0, 1 << 30).toInt();
    Widget pill;
    if (status == 'ongoing') {
      pill = RkPill(left == null ? 'Writing' : _clock(left), Colors.orange.shade800);
    } else if (status == 'completed') {
      pill = RkPill(_endedBy('${s['ended_by']}'), Colors.green.shade700);
    } else {
      pill = RkPill('Not started', cs.outline);
    }
    return RkCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: status == 'not_started' ? null : () => _student(s),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              if ('${s['reg_number']}'.isNotEmpty) Text('${s['reg_number']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ]),
          ),
          if (_busyId == id) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) else pill,
        ]),
        if (status != 'not_started') ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: total > 0 ? (answered / total).clamp(0.0, 1.0) : 0, minHeight: 7, backgroundColor: cs.surfaceContainerHighest),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Text('Answered $answered of $total', style: t.bodySmall),
            const Spacer(),
            if (warn > 0) Text('Warnings $warn of $maxW', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: warn >= maxW ? cs.error : Colors.deepOrange)),
          ]),
          if ('${s['device']}'.isNotEmpty) Text('Device: ${s['device']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          if (((s['alerts'] as num?) ?? 0) > 0)
            Text('Another device tried (${s['alerts']}): ${s['last_alert']}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.error)),
        ],
      ]),
    );
  }
}
