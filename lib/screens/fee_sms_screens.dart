import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'parent_sms_screens.dart' show BuySmsScreen;
import 'widgets.dart';

const _defaultTemplate = 'Dear {parent}, {student} ({class}) owes {balance} school fees for {term}. Please pay soon. Thank you. {school}';

const _fields = {
  '{parent}': 'Parent name',
  '{student}': 'Student',
  '{class}': 'Class',
  '{balance}': 'Amount owed',
  '{term}': 'Term',
  '{session}': 'Session',
  '{school}': 'School name',
};

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

void _toast(BuildContext c, String m) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Widget _fsHeader(BuildContext context, String title, String subtitle) {
  return CurvedHeader(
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
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
        ]),
      ),
    ),
  );
}

/// Write a fee reminder (or keep the default one), choose the class and the smallest amount owed, then review who gets what.
class FeeReminderSmsScreen extends ConsumerStatefulWidget {
  const FeeReminderSmsScreen({super.key});

  @override
  ConsumerState<FeeReminderSmsScreen> createState() => _FeeReminderSmsScreenState();
}

class _FeeReminderSmsScreenState extends ConsumerState<FeeReminderSmsScreen> {
  final _msg = TextEditingController(text: _defaultTemplate);
  final _min = TextEditingController();
  List<Map<String, dynamic>> _classes = [];
  int? _sid, _tid, _cid; // _cid null = all classes
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _msg.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _msg.dispose();
    _min.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final o = Map<String, dynamic>.from(await ref.read(appProvider.notifier).cachedGet('fees/options') as Map);
      _sid = (o['current_session_id'] as num?)?.toInt();
      _tid = (o['current_term_id'] as num?)?.toInt();
      _classes = _maps(o['classes']);
      if (_sid == null || _tid == null) _error = 'Set the current session and term first (School settings).';
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _insert(String token) {
    final v = _msg.value;
    final sel = v.selection;
    final at = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    final text = v.text.replaceRange(at, end, token);
    _msg.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: at + token.length));
  }

  Map<String, dynamic> get _body => {
        'session_id': _sid,
        'term_id': _tid,
        if (_cid != null) 'class_ids': [_cid],
        'min_balance': double.tryParse(_min.text.trim()) ?? 0,
        'message': _msg.text.trim(),
      };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final len = _msg.text.length;
    final pages = len == 0 ? 0 : (len / 160).ceil();
    return Scaffold(
      body: Column(children: [
        _fsHeader(context, 'Fee reminder SMS', 'Send fee reminders to parents who owe.'),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(Icons.info_outline, color: cs.primary, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Each parent who owes fees for the current term gets their own message. Parents with more than one child owing get one message with the total.',
                              style: t.bodySmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 14),
                      PickCard<int?>(
                        label: 'Class',
                        icon: Icons.class_outlined,
                        value: _cid,
                        items: [
                          const DropdownMenuItem<int?>(value: null, child: Text('All classes')),
                          for (final c in _classes) DropdownMenuItem<int?>(value: (c['id'] as num).toInt(), child: Text('${c['name']}')),
                        ],
                        onChanged: (v) => setState(() => _cid = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _min,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Only students owing at least (optional)', prefixText: 'N '),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text('Message', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                            TextButton(
                              style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
                              onPressed: () => _msg.text = _defaultTemplate,
                              child: const Text('Use default message'),
                            ),
                          ]),
                          TextField(controller: _msg, minLines: 4, maxLines: 8, maxLength: 600, decoration: const InputDecoration(alignLabelWithHint: true)),
                          Text('$len characters, about $pages message page${pages == 1 ? '' : 's'} per parent. Each page uses units.',
                              style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                          const SizedBox(height: 12),
                          Text('Tap to add to the message', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            for (final e in _fields.entries) ActionChip(label: Text(e.value), onPressed: () => _insert(e.key)),
                          ]),
                          const SizedBox(height: 10),
                          Text('Amounts are written like "N 2000" (no naira sign) because some networks block the sign.',
                              style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        ]),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _msg.text.trim().isEmpty
                            ? null
                            : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FeeReminderReviewScreen(body: _body))),
                        icon: const Icon(Icons.visibility_outlined),
                        label: const Text('Review recipients and messages'),
                      ),
                    ]),
        ),
      ]),
    );
  }
}

class FeeReminderReviewScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> body;
  const FeeReminderReviewScreen({super.key, required this.body});

  @override
  ConsumerState<FeeReminderReviewScreen> createState() => _FeeReminderReviewScreenState();
}

class _FeeReminderReviewScreenState extends ConsumerState<FeeReminderReviewScreen> {
  Map<String, dynamic>? _d;
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _d = null;
      _error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'sms/fees/preview', body: widget.body) as Map);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() {});
  }

  Future<void> _send() async {
    final d = _d!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Send reminders?'),
        content: Text('${d['recipients']} parents will get their own message. About ${d['units']} units will be used. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Send now')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _sending = true);
    try {
      final r = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'sms/fees/send', body: widget.body) as Map);
      if (!mounted) return;
      _toast(context, '${r['message']}');
      Navigator.of(context).pop();
      return;
    } on ApiException catch (e) {
      if (mounted) _toast(context, e.message);
    } catch (_) {
      if (mounted) _toast(context, 'Could not send. Check your connection.');
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: const Text('Review fee reminders')),
      body: _error != null
          ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : Builder(builder: (context) {
                  final msgs = _maps(d['messages']);
                  final skipped = _maps(d['skipped']);
                  final units = (d['units'] as num).toInt();
                  final bal = (d['balance_units'] as num).toInt();
                  final short = units > bal;
                  return Column(children: [
                    Expanded(
                      child: ListView(padding: const EdgeInsets.all(16), children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${d['term']}, ${d['session']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 6),
                              Text('${d['recipients']} parents will get a message, for ${d['students']} students owing in total N ${d['total_owed']}.'),
                              const SizedBox(height: 4),
                              Text('Units needed: $units. Your balance: $bal.', style: TextStyle(color: short ? cs.error : null, fontWeight: short ? FontWeight.w700 : null)),
                              if ('${d['sender_name']}'.isNotEmpty) Text('Sender name: ${d['sender_name']}'),
                              if (short) ...[
                                const SizedBox(height: 8),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                                  onPressed: () async {
                                    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuySmsScreen()));
                                    if (mounted) _load();
                                  },
                                  child: const Text('Buy SMS units'),
                                ),
                              ],
                            ]),
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (msgs.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No parent with a valid phone number owes fees for this choice.')),
                        for (final m in msgs)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Expanded(child: Text('${m['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                                  Text('${m['phone']}', style: t.bodySmall),
                                ]),
                                Text('${m['students']}', style: t.bodySmall),
                                const SizedBox(height: 6),
                                Text('${m['text']}'),
                                const SizedBox(height: 4),
                                Text('${m['pages']} page${(m['pages'] as num) == 1 ? '' : 's'}', style: t.bodySmall),
                              ]),
                            ),
                          ),
                        if (skipped.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text('Not included (${skipped.length})', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          for (final s in skipped) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('${s['students']}'), subtitle: Text('${s['name']}: ${s['reason']}')),
                        ],
                      ]),
                    ),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: FilledButton(
                          onPressed: _sending || msgs.isEmpty || short ? null : _send,
                          child: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text('Send ${msgs.length} reminders'),
                        ),
                      ),
                    ),
                  ]);
                }),
    );
  }
}
