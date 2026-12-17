import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'parent_sms_screens.dart' show BuySmsScreen;
import 'rk_kit.dart';
import 'widgets.dart';

const _defaultTemplate = 'Dear {parent}, {student} ({class}) owes {balance} school fees for {term}. Please pay soon. Thank you. {school}';

const _fieldIcons = {
  '{parent}': Icons.people_outline,
  '{student}': Icons.person_outline,
  '{class}': Icons.school_outlined,
  '{balance}': Icons.payments_outlined,
  '{term}': Icons.layers_outlined,
  '{session}': Icons.calendar_month_outlined,
  '{school}': Icons.apartment_outlined,
};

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
                        decoration: InputDecoration(
                          labelText: 'Only students owing at least (optional)',
                          prefixText: 'N ',
                          prefixIcon: Icon(Icons.filter_alt_outlined, color: cs.primary),
                        ),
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
                            for (final e in _fields.entries)
                              ActionChip(
                                avatar: Icon(_fieldIcons[e.key], size: 18, color: cs.primary),
                                label: Text(e.value),
                                onPressed: () => _insert(e.key),
                              ),
                          ]),
                          const SizedBox(height: 10),
                          RkFact(Icons.info_outline, 'Amounts are written like "N 2000" (no naira sign) because some networks block the sign.', color: cs.onSurfaceVariant),
                        ]),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _msg.text.trim().isEmpty
                            ? null
                            : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FeeReminderReviewScreen(body: _body))),
                        icon: const Icon(Icons.send_outlined),
                        label: const Text('Review and send'),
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
    final ok = await rkConfirm(context,
        title: 'Send reminders?',
        text: '${d['recipients']} parents will get their own message. About ${d['units']} units will be used. This cannot be undone.',
        action: 'Send now',
        icon: Icons.send_outlined);
    if (!ok) return;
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
      body: Column(children: [
        _fsHeader(context, 'Review fee reminders', 'Check who gets what before sending.'),
        Expanded(
          child: _error != null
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
                            RkCard(
                              accent: short ? cs.error : cs.primary,
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  const RkTile(Icons.sms_outlined, size: 42),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text('${d['term']}, ${d['session']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                                ]),
                                const SizedBox(height: 10),
                                Text('${d['recipients']} parents will get a message, for ${d['students']} students owing in total N ${d['total_owed']}.'),
                                const SizedBox(height: 8),
                                Wrap(spacing: 8, runSpacing: 6, children: [
                                  RkPill('Units needed: $units', cs.primary),
                                  RkPill('Balance: $bal', short ? cs.error : Colors.green.shade700),
                                ]),
                                if ('${d['sender_name']}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: RkFact(Icons.badge_outlined, 'Sender name: ${d['sender_name']}')),
                                if (short) ...[
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                                    onPressed: () async {
                                      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuySmsScreen()));
                                      if (mounted) _load();
                                    },
                                    icon: const Icon(Icons.shopping_cart_outlined),
                                    label: const Text('Buy SMS units'),
                                  ),
                                ],
                              ]),
                            ),
                            if (msgs.isEmpty) const RkEmpty('No parent with a valid phone number owes fees for this choice.', icon: Icons.sms_outlined),
                            for (final m in msgs)
                              RkCard(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    PersonAvatar(name: '${m['name']}', radius: 20),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text('${m['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                                        Text('${m['students']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                      ]),
                                    ),
                                    RkPill('${m['pages']} page${(m['pages'] as num) == 1 ? '' : 's'}', cs.primary),
                                  ]),
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(12)),
                                    child: Text('${m['text']}'),
                                  ),
                                  const SizedBox(height: 6),
                                  RkFact(Icons.phone_outlined, '${m['phone']}'),
                                ]),
                              ),
                            if (skipped.isNotEmpty) ...[
                              RkSection('Not included (${skipped.length})'),
                              for (final s in skipped)
                                RkCard(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(12),
                                  child: Row(children: [
                                    RkTile(Icons.person_off_outlined, color: cs.error, size: 38),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text('${s['students']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                        Text('${s['name']}: ${s['reason']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                      ]),
                                    ),
                                  ]),
                                ),
                            ],
                          ]),
                        ),
                        SafeArea(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                            child: SizedBox(
                              width: double.infinity,
                              child: RkButton('Send ${msgs.length} reminders', icon: Icons.send_outlined, busy: _sending, onPressed: msgs.isEmpty || short ? null : _send),
                            ),
                          ),
                        ),
                      ]);
                    }),
        ),
      ]),
    );
  }
}
