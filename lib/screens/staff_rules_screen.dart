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

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  static const _icons = [Icons.balance, Icons.event_note_outlined, Icons.assignment_outlined, Icons.groups_outlined, Icons.rule_folder_outlined, Icons.verified_user_outlined];
  static const _tints = [Color(0xFFE08A00), Color(0xFF6C4DD8), Color(0xFF6C4DD8), Color(0xFFE08A00)];

  Widget _sheetHead(BuildContext ctx, IconData icon, String title, {String? sub}) {
    final cs = Theme.of(ctx).colorScheme;
    return Row(children: [
      Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
        child: Icon(icon, color: cs.primary),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          if (sub != null) Text(sub, style: TextStyle(color: cs.onSurfaceVariant)),
        ]),
      ),
      IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
    ]);
  }

  Future<void> _edit([Map<String, dynamic>? rule]) async {
    final title = TextEditingController(text: rule?['title']?.toString() ?? '');
    final content = TextEditingController(text: rule?['content']?.toString() ?? '');
    final ok = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _sheetHead(ctx, rule == null ? Icons.note_add_outlined : Icons.edit_note, rule == null ? 'Add rule' : 'Edit rule'),
              const SizedBox(height: 16),
              TextField(
                controller: title,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Rule title', hintText: 'Enter a clear, concise title', prefixIcon: Icon(Icons.description_outlined)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: content,
                minLines: 5,
                maxLines: 12,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Rule content', hintText: 'Enter the rule details, guidelines or instructions...', alignLabelWithHint: true),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.info_outline, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Clearly explain the rule so all staff can easily understand it. Start a line with "-" to make a bullet point.', style: TextStyle(fontSize: 12.5))),
                ]),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.check), label: const Text('Save rule')),
            ]),
          ),
        );
      },
    );
    if (ok != true) return;
    await _call('staff-rules/save', {if (rule != null) 'id': rule['id'], 'title': title.text, 'content': content.text},
        done: rule == null ? 'Rule added.' : 'Rule updated.');
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    final cs = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: cs.error.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(Icons.delete_outline, color: cs.error, size: 30),
            ),
            const SizedBox(height: 14),
            const Text('Delete rule?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(r['title'].toString(), textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete'),
                ),
              ),
            ]),
          ]),
        ),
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
    final frac = _staff.isEmpty ? 0.0 : done / _staff.length;
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.8,
          builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
            _sheetHead(ctx, Icons.groups_outlined, 'Acknowledgements', sub: '$done of ${_staff.length} acknowledged'),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: frac, minHeight: 10, backgroundColor: cs.primary.withValues(alpha: 0.12)),
            ),
            const SizedBox(height: 16),
            for (final s in _staff)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                ),
                child: Row(children: [
                  CircleAvatar(
                    radius: 21,
                    backgroundColor: s['acknowledged_at'] != null ? cs.primary.withValues(alpha: 0.12) : cs.surfaceContainerHighest,
                    child: Text(_ini(s['name'].toString()), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: s['acknowledged_at'] != null ? cs.primary : cs.onSurfaceVariant)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(s['acknowledged_at'] != null ? 'Acknowledged ${s['acknowledged_at'].toString().split(' ').first}' : 'Not yet',
                          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                    ]),
                  ),
                  Icon(s['acknowledged_at'] != null ? Icons.check_circle : Icons.radio_button_unchecked,
                      color: s['acknowledged_at'] != null ? const Color(0xFF1E9E5A) : cs.outline),
                ]),
              ),
          ]),
        );
      },
    );
  }

  /// Rule text: lines starting with "-", "*" or a bullet become bullet points; "Word - explanation" bolds the word.
  Widget _content(String text, ColorScheme cs) {
    final lines = text.split('\n');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final raw in lines)
        if (raw.trim().isNotEmpty) ...[
          () {
            final m = RegExp(r'^\s*[-*\u2022]\s+(.*)$').firstMatch(raw);
            if (m == null) {
              return Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(raw.trim(), style: const TextStyle(fontSize: 14, height: 1.35)));
            }
            final body = m.group(1)!;
            final k = RegExp(r'\s[\u2014\u2013-]\s').firstMatch(body);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6, left: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 10),
                  child: Container(width: 6, height: 6, decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle)),
                ),
                Expanded(
                  child: k == null
                      ? Text(body, style: const TextStyle(fontSize: 14, height: 1.35))
                      : Text.rich(TextSpan(style: const TextStyle(fontSize: 14, height: 1.35), children: [
                          TextSpan(text: body.substring(0, k.start), style: const TextStyle(fontWeight: FontWeight.w800)),
                          TextSpan(text: body.substring(k.start)),
                        ])),
                ),
              ]),
            );
          }(),
        ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final done = _staff.where((s) => s['acknowledged_at'] != null).length;
    return Scaffold(
      floatingActionButton: _isAdmin ? FloatingActionButton.extended(onPressed: _busy ? null : () => _edit(), icon: const Icon(Icons.add), label: const Text('Add rule')) : null,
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
                const Expanded(child: Text('Rules & regulations', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
                if (_isAdmin)
                  Material(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _showAcks,
                      child: const SizedBox(width: 46, height: 46, child: Icon(Icons.fact_check_outlined, color: Colors.white)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
                    if (_error != null) ErrorBox(_error!),
                    if (_isAdmin && _staff.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: _showAcks,
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                            ),
                            child: Row(children: [
                              Icon(Icons.groups_outlined, color: cs.primary, size: 30),
                              const SizedBox(width: 8),
                              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${_staff.length}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                                Text('Staff', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                              ]),
                              Container(width: 1, height: 36, margin: const EdgeInsets.symmetric(horizontal: 14), color: cs.outlineVariant),
                              Icon(Icons.check_circle_outline, color: cs.primary, size: 30),
                              const SizedBox(width: 8),
                              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('$done', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                                Text('Acknowledged', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                              ]),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                  Text('$done of ${_staff.length}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.primary)),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: LinearProgressIndicator(value: done / _staff.length, minHeight: 7, backgroundColor: cs.primary.withValues(alpha: 0.12)),
                                  ),
                                ]),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    if (_error == null && _rules.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Text(_isAdmin ? 'No rules yet. Tap Add rule to write the first one.' : 'No rules and regulations have been added yet.', textAlign: TextAlign.center),
                      ),
                    for (var i = 0; i < _rules.length; i++)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(color: _tints[i % _tints.length].withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
                            child: Icon(_icons[i % _icons.length], color: _tints[i % _tints.length]),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                                  child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: cs.primary)),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(_rules[i]['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
                                if (_isAdmin)
                                  SizedBox(
                                    width: 32,
                                    height: 32,
                                    child: PopupMenuButton<String>(
                                      padding: EdgeInsets.zero,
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
                                  ),
                              ]),
                              const SizedBox(height: 8),
                              _content(_rules[i]['content'].toString(), cs),
                            ]),
                          ),
                        ]),
                      ),
                    if (!_isAdmin && _rules.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      if (_ackAt != null)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: const Color(0xFF1E9E5A).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
                          child: Row(children: [
                            const Icon(Icons.check_circle, color: Color(0xFF1E9E5A)),
                            const SizedBox(width: 10),
                            Expanded(child: Text('You acknowledged these rules on ${_ackAt!.split(' ').first}.')),
                          ]),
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
        ),
      ]),
    );
  }
}
