import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import '../screens/rk_kit.dart' show RkCard, RkPill, RkTile, RkEmpty;
import '../screens/widgets.dart';
import 'cbt_exam_screen.dart';

/// Whether the student's home shows the CBT row: only when an exam is open, coming up or already started.
final cbtCardProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    final d = await ref.read(appProvider.notifier).authed('GET', 'student/cbt');
    return d is Map && d['show_card'] == true;
  } catch (_) {
    return false;
  }
});

/// The student's CBT exams: what is open now, what is coming, what is finished.
class CbtExamListScreen extends ConsumerStatefulWidget {
  const CbtExamListScreen({super.key});
  @override
  ConsumerState<CbtExamListScreen> createState() => _CbtExamListScreenState();
}

class _CbtExamListScreenState extends ConsumerState<CbtExamListScreen> {
  List<Map<String, dynamic>> _exams = [];
  bool _loading = true;
  String? _error;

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
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'student/cbt') as Map);
      if (!mounted) return;
      setState(() {
        _exams = ((d['exams'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e'.contains('Exception') ? 'Could not load your exams. Check your connection.' : '$e';
        _loading = false;
      });
    }
  }

  Future<void> _open(Map<String, dynamic> e) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CbtExamScreen(examId: (e['id'] as num).toInt(), title: '${e['title']}', maxWarnings: ((e['max_warnings'] ?? 3) as num).toInt(), autoSubmit: e['auto_submit'] != false)));
    if (mounted) _load();
  }

  String _when(String s) {
    final d = DateTime.tryParse(s);
    if (d == null) return s;
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${m[d.month - 1]}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('CBT exams')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_loading)
            const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
          else if (_error != null) ...[
            ErrorBox(_error!),
            TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          ] else if (_exams.isEmpty)
            const RkEmpty('There are no exams for your class yet.', icon: Icons.quiz_outlined)
          else
            for (final e in _exams) _card(e, cs, t),
        ]),
      ),
    );
  }

  Widget _card(Map<String, dynamic> e, ColorScheme cs, TextTheme t) {
    final state = '${e['state']}';
    final win = '${e['window']}';
    final canTake = (state == 'ongoing') || (state == 'new' && win == 'open');
    Widget pill;
    if (state == 'completed') {
      pill = RkPill('Submitted', Colors.green);
    } else if (state == 'ongoing') {
      pill = RkPill('In progress', Colors.orange);
    } else if (win == 'open') {
      pill = RkPill('Open now', cs.primary);
    } else if (win == 'upcoming') {
      pill = RkPill('Not open yet', cs.outline);
    } else {
      pill = RkPill('Closed', cs.outline);
    }
    final subs = ((e['subjects'] as List?) ?? const []).join(', ');
    return RkCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: canTake ? () => _open(e) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          RkTile(Icons.quiz, color: cs.primary),
          const SizedBox(width: 12),
          Expanded(child: Text('${e['title']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
          pill,
        ]),
        const SizedBox(height: 10),
        if (subs.isNotEmpty) Text(subs, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        Text('${e['duration']} minutes', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        Text('Opens ${_when('${e['start_date']}')}  |  Closes ${_when('${e['end_date']}')}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        if (canTake) ...[
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerRight, child: FilledButton(onPressed: () => _open(e), child: Text(state == 'ongoing' ? 'Continue exam' : 'Start exam'))),
        ],
      ]),
    );
  }
}
