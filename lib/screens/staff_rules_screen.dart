import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// School rules and regulations. Every staff member reads and acknowledges; the admin adds, edits, reorders and sees who has acknowledged.
class StaffRulesScreen extends ConsumerStatefulWidget {
  const StaffRulesScreen({super.key});
  @override
  ConsumerState<StaffRulesScreen> createState() => _StaffRulesScreenState();
}

class _StaffRulesScreenState extends ConsumerState<StaffRulesScreen> {
  List<Map<String, dynamic>> _rules = [];
  List<Map<String, dynamic>> _staff = [];
  bool _isAdmin = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _ackAt;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'staff-rules') as Map);
      _rules = _maps(d['rules']);
      _staff = _maps(d['staff']);
      _isAdmin = d['is_admin'] == true;
      _ackAt = d['acknowledged_at']?.toString();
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

  Future<void> _call(String path, Map<String, dynamic> body, {String? done}) async {
    setState(() => _busy = true);
    try {
      await _ctrl.authed('POST', path, body: body);
      if (done != null) _say(done);
      await _load(quiet: true);
    } on ApiException catch (e) {
      _say(e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _edit([Map<String, dynamic>? rule]) async {
    final title = TextEditingController(text: rule?['title']?.toString() ?? '');
    final content = TextEditingController(text: rule?['content']?.toString() ?? '');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(rule == null ? 'Add rule' : 'Edit rule', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: 12),
          TextField(controller: content, minLines: 4, maxLines: 10, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Content')),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ]),
      ),
    );
    if (ok != true) return;
    await _call('staff-rules/save', {if (rule != null) 'id': rule['id'], 'title': title.text, 'content': content.text},
        done: rule == null ? 'Rule added.' : 'Rule updated.');
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete rule?'),
        content: Text(r['title'].toString()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await _call('staff-rules/delete', {'id': r['id']}, done: 'Rule deleted.');
  }

  Future<void> _move(int i, int delta) async {
    final j = i + delta;
    if (j < 0 || j >= _rules.length) return;
    final ids = _rules.map((r) => r['id']).toList();
    final t = ids[i];
    ids[i] = ids[j];
    ids[j] = t;
    await _call('staff-rules/order', {'ids': ids});
  }

  void _showAcks() {
    final done = _staff.where((s) => s['acknowledged_at'] != null).length;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
          Text('Acknowledgements: $done of ${_staff.length}', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final s in _staff)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(s['acknowledged_at'] != null ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: s['acknowledged_at'] != null ? Colors.green.shade600 : Theme.of(ctx).colorScheme.outline),
              title: Text(s['name'].toString()),
              subtitle: Text(s['acknowledged_at'] != null ? 'Acknowledged ${s['acknowledged_at'].toString().split(' ').first}' : 'Not yet'),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Rules and regulations'), actions: [
        if (_isAdmin) IconButton(tooltip: 'Who has acknowledged', icon: const Icon(Icons.fact_check_outlined), onPressed: _showAcks),
      ]),
      floatingActionButton: _isAdmin ? FloatingActionButton.extended(onPressed: _busy ? null : () => _edit(), icon: const Icon(Icons.add), label: const Text('Add rule')) : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
                if (_error != null) ErrorBox(_error!),
                if (_error == null && _rules.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Text(_isAdmin ? 'No rules yet. Tap Add rule to write the first one.' : 'No rules and regulations have been added yet.', textAlign: TextAlign.center),
                  ),
                for (var i = 0; i < _rules.length; i++)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                          const SizedBox(width: 10),
                          Expanded(child: Text(_rules[i]['title'].toString(), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                          if (_isAdmin)
                            PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'edit') _edit(_rules[i]);
                                if (v == 'up') _move(i, -1);
                                if (v == 'down') _move(i, 1);
                                if (v == 'del') _delete(_rules[i]);
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                if (i > 0) const PopupMenuItem(value: 'up', child: Text('Move up')),
                                if (i < _rules.length - 1) const PopupMenuItem(value: 'down', child: Text('Move down')),
                                const PopupMenuItem(value: 'del', child: Text('Delete')),
                              ],
                            ),
                        ]),
                        const SizedBox(height: 8),
                        Text(_rules[i]['content'].toString(), style: t.bodyMedium),
                      ]),
                    ),
                  ),
                if (!_isAdmin && _rules.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  if (_ackAt != null)
                    Card(
                      color: Colors.green.withOpacity(0.12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          Icon(Icons.check_circle, color: Colors.green.shade600),
                          const SizedBox(width: 10),
                          Expanded(child: Text('You acknowledged these rules on ${_ackAt!.split(' ').first}.')),
                        ]),
                      ),
                    )
                  else ...[
                    const Text('By tapping the button below you confirm that you have read, understood and agree to abide by these rules.'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _call('staff-rules/ack', {}, done: 'Thank you. Your acknowledgement is saved.'),
                      icon: const Icon(Icons.check),
                      label: const Text('I have read and agree'),
                    ),
                  ],
                ],
              ]),
            ),
    );
  }
}
