import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'campus_widgets.dart' show campusMsg;
import 'rk_kit.dart';
import 'widgets.dart';

/// Who changed which score, and when (website: manage-students/score_history.php). Admin can put an earlier mark back.
class ScoreHistoryScreen extends ConsumerStatefulWidget {
  const ScoreHistoryScreen({super.key});

  @override
  ConsumerState<ScoreHistoryScreen> createState() => _ScoreHistoryScreenState();
}

class _ScoreHistoryScreenState extends ConsumerState<ScoreHistoryScreen> {
  final _student = TextEditingController();
  final _by = TextEditingController();
  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _classes = [];
  int _total = 0, _page = 1, _per = 50;
  int? _class;
  String _source = '';
  DateTime? _from, _to;
  bool _loading = true, _canRestore = false, _busy = false, _filters = false;
  String? _error;

  static const _sources = {'': 'All', 'app': 'Mobile app', 'web': 'Website', 'web-bulk': 'Website (bulk)', 'restore': 'Put back'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _student.dispose();
    _by.dispose();
    super.dispose();
  }

  String _d(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _load({int page = 1}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ref.read(appProvider.notifier).authed('GET', 'scores/history', query: {
        'page': '$page',
        if (_class != null) 'class': '$_class',
        if (_student.text.trim().isNotEmpty) 'student': _student.text.trim(),
        if (_by.text.trim().isNotEmpty) 'by': _by.text.trim(),
        if (_source.isNotEmpty) 'source': _source,
        if (_from != null) 'from': _d(_from!),
        if (_to != null) 'to': _d(_to!),
      });
      final m = Map<String, dynamic>.from(r as Map);
      _rows = ((m['rows'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _classes = ((m['classes'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _total = (m['total'] as num?)?.toInt() ?? 0;
      _page = (m['page'] as num?)?.toInt() ?? page;
      _per = (m['per'] as num?)?.toInt() ?? 50;
      _canRestore = m['can_restore'] == true;
    } catch (e) {
      _error = campusMsg(e, 'Could not load the score history.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pick(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? now,
      firstDate: DateTime(now.year - 6),
      lastDate: DateTime(now.year + 1),
    );
    if (d != null) {
      setState(() => from ? _from = d : _to = d);
    }
  }

  Future<void> _restore(Map<String, dynamic> r) async {
    final ok = await rkConfirm(context,
        title: 'Put the earlier marks back?',
        text: '${r['student']} - ${r['subject']}. The marks go back to what they were before this change.',
        action: 'Put back',
        icon: Icons.undo);
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final res = await ref.read(appProvider.notifier).authed('POST', 'scores/history/restore', body: {'id': r['id']});
      final msg = res is Map && res['message'] != null ? '${res['message']}' : 'The earlier marks were put back.';
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load(page: _page);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(campusMsg(e, 'Could not put the marks back.'))));
    }
    if (mounted) setState(() => _busy = false);
  }

  String _v(dynamic v) => v == null ? '-' : '$v';

  List<Widget> _changes(Map<String, dynamic> r, TextTheme t, ColorScheme cs) {
    final o = Map<String, dynamic>.from(r['old'] as Map);
    final n = Map<String, dynamic>.from(r['new'] as Map);
    const labels = {'ca1': '1st CA', 'ca2': '2nd CA', 'exam': 'Exam'};
    final out = <Widget>[];
    labels.forEach((k, label) {
      if (o[k] == n[k]) return;
      out.add(Text.rich(TextSpan(children: [
        TextSpan(text: '$label: '),
        TextSpan(text: _v(o[k]), style: TextStyle(color: cs.onSurfaceVariant)),
        const TextSpan(text: '  to  '),
        TextSpan(text: _v(n[k]), style: const TextStyle(fontWeight: FontWeight.w800)),
      ]), style: t.bodyMedium));
    });
    return out;
  }

  Widget _filterBox(ColorScheme cs) {
    return RkCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DropdownButtonFormField<int?>(
          value: _class,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Class'),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('All classes')),
            for (final c in _classes) DropdownMenuItem<int?>(value: (c['id'] as num).toInt(), child: Text('${c['name']}')),
          ],
          onChanged: (v) => setState(() => _class = v),
        ),
        const SizedBox(height: 10),
        TextField(controller: _student, decoration: const InputDecoration(labelText: 'Student name')),
        const SizedBox(height: 10),
        TextField(controller: _by, decoration: const InputDecoration(labelText: 'Changed by')),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _source,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Where it was changed'),
          items: [for (final e in _sources.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => _source = v ?? ''),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => _pick(true), child: Text(_from == null ? 'From date' : _d(_from!)))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: () => _pick(false), child: Text(_to == null ? 'To date' : _d(_to!)))),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                setState(() {
                  _class = null;
                  _source = '';
                  _from = null;
                  _to = null;
                  _student.clear();
                  _by.clear();
                });
                _load();
              },
              child: const Text('Clear'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: FilledButton(onPressed: () => _load(), child: const Text('Show'))),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final pages = (_total / _per).ceil();
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => _load(page: _page),
        child: ListView(padding: EdgeInsets.zero, children: [
          const RkHeader('Score history', subtitle: 'Who changed which score, and when'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _filters = !_filters),
                  icon: Icon(_filters ? Icons.expand_less : Icons.filter_list),
                  label: Text(_filters ? 'Hide filters' : 'Filters'),
                ),
              ),
              if (_filters) _filterBox(cs),
              if (_loading)
                const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                ErrorBox(_error!)
              else if (_rows.isEmpty)
                const RkEmpty('Nothing logged yet for these filters.', icon: Icons.history)
              else ...[
                Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('$_total change(s)', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant))),
                for (final r in _rows)
                  RkCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text('${r['student']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
                        RkPill(_sources['${r['source']}'] ?? '${r['source']}', accentAt(r['source'] == 'app' ? 1 : (r['source'] == 'restore' ? 2 : 0))),
                      ]),
                      const SizedBox(height: 2),
                      Text('${r['subject']}${'${r['class']}'.isEmpty ? '' : ' - ${r['class']}'}${'${r['term']}'.isEmpty ? '' : ' - ${r['term']}'}',
                          style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      const SizedBox(height: 8),
                      ..._changes(r, t, cs),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: Text('${'${r['by']}'.isEmpty ? '-' : r['by']}  |  ${r['when']}', style: t.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                        ),
                        if (_canRestore)
                          TextButton(onPressed: _busy ? null : () => _restore(r), child: const Text('Put back')),
                      ]),
                    ]),
                  ),
                if (pages > 1)
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    OutlinedButton(onPressed: _page > 1 ? () => _load(page: _page - 1) : null, child: const Text('Newer')),
                    Text('Page $_page of $pages', style: t.bodySmall),
                    OutlinedButton(onPressed: _page < pages ? () => _load(page: _page + 1) : null, child: const Text('Older')),
                  ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
