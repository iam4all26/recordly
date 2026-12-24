import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'parent_pin_screen.dart';
import 'rk_kit.dart' show RkHeader, RkCard, RkPill, RkTile, RkEmpty, RkPillTabs, RkInfo;
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// A parent opens their child's saved report sheet (PDF) for each term. Whether it is free or needs a PIN is the school's choice.
class ParentResultsScreen extends ConsumerStatefulWidget {
  final int studentId;
  const ParentResultsScreen({super.key, this.studentId = 0});

  @override
  ConsumerState<ParentResultsScreen> createState() => _ParentResultsScreenState();
}

class _ParentResultsScreenState extends ConsumerState<ParentResultsScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  late int _student = widget.studentId;

  AppController get _ctrl => ref.read(appProvider.notifier);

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
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parent/results', query: {if (_student > 0) 'student_id': '$_student'}) as Map);
      _student = _n((_d!['child'] as Map)['id']).toInt();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _save(Map d, String term) async {
    final saved = await saveDownload(
      dialogTitle: 'Save report sheet',
      fileName: '${d['filename']}',
      allowedExtensions: const ['pdf'],
      bytes: base64Decode('${d['pdf']}'),
    );
    if (saved == null && mounted) _say('Not saved.');
  }

  Future<void> _open(Map<String, dynamic> r) async {
    if (_busy) return;
    final access = '${r['access']}';
    final q = {'student_id': '$_student', 'session_id': '${r['session_id']}', 'term_id': '${r['term_id']}'};
    setState(() => _busy = true);
    try {
      if (access == 'pin') {
        setState(() => _busy = false);
        final pin = await _askPin('${r['term']}  |  ${r['session']}');
        if (pin == null || pin.isEmpty || !mounted) return;
        setState(() => _busy = true);
        final d = await _ctrl.authed('POST', 'parent/results/unlock', body: {...q, 'pin': pin}) as Map;
        await _save(d, '${r['term']}');
        await _load();
      } else {
        final d = await _ctrl.authed('GET', 'parent/results/pdf', query: q) as Map;
        await _save(d, '${r['term']}');
        await _load();
      }
    } on ApiException catch (e) {
      _say(e.message);
      await _load();
    } catch (_) {
      _say('Could not open the result. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<String?> _askPin(String title) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter result PIN'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            maxLength: 15,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(hintText: 'PIN', border: OutlineInputBorder()),
          ),
          Text('A PIN opens one child\'s result for one term, up to 5 times. Need one? Close this and tap Buy a result PIN.', style: Theme.of(ctx).textTheme.bodySmall),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Open result')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final students = (_d?['students'] as List? ?? const []).whereType<Map>().toList();
    final results = (_d?['results'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final mode = '${_d?['mode']}';
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          RkHeader('Results', subtitle: _d == null ? 'Your child\'s report sheets' : '${(_d!['child'] as Map)['name']}'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: _loading
                ? const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                : _error != null
                    ? ErrorBox(_error!)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (students.length > 1) ...[
                          RkPillTabs(
                            labels: [for (final s in students) '${s['name']}'.split(' ').first],
                            index: students.indexWhere((s) => _n(s['id']).toInt() == _student).clamp(0, students.length - 1).toInt(),
                            onChanged: (i) {
                              _student = _n(students[i]['id']).toInt();
                              _load();
                            },
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (mode == 'pin')
                          const RkInfo('A result PIN is needed for each term.', icon: Icons.pin)
                        else if (mode == 'free_current')
                          const RkInfo('The current term is free. Earlier terms need a result PIN.', icon: Icons.pin),
                        if (mode != 'free') ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ParentPinScreen())).then((_) => _load()),
                            icon: const Icon(Icons.shopping_cart_outlined),
                            label: const Text('Buy a result PIN'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (results.isEmpty) const RkEmpty('No report sheet has been published for this child yet.', icon: Icons.description_outlined),
                        for (final r in results)
                          RkCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            onTap: _busy ? null : () => _open(r),
                            child: Row(children: [
                              RkTile(Icons.description, color: r['access'] == 'pin' ? cs.outline : Colors.green),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${r['term']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                                  Text('${r['session']}${r['current'] == true ? '  |  Current term' : ''}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                ]),
                              ),
                              r['access'] == 'free'
                                  ? const RkPill('Free', Colors.green)
                                  : r['access'] == 'unlocked'
                                      ? RkPill('Unlocked | ${r['uses_left']} left', Colors.green)
                                      : RkPill('PIN needed', cs.error),
                            ]),
                          ),
                        if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: Center(child: CircularProgressIndicator())),
                      ]),
          ),
        ]),
      ),
    );
  }
}
