import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard, RkTile, RkEmpty;
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

String _when(dynamic raw) {
  final s = '$raw';
  return s.length >= 16 ? s.substring(0, 16) : s;
}

/// The unread count for the badge on the parent home.
final parentUnreadProvider = FutureProvider.autoDispose<int>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  try {
    final d = await ref.read(appProvider.notifier).authed('GET', 'parent/messages');
    return d is Map ? _n(d['unread']).toInt() : 0;
  } catch (_) {
    return 0;
  }
});

/// Conversations between the parent and the school (website parent/messages.php).
class ParentMessagesScreen extends ConsumerStatefulWidget {
  const ParentMessagesScreen({super.key});

  @override
  ConsumerState<ParentMessagesScreen> createState() => _ParentMessagesScreenState();
}

class _ParentMessagesScreenState extends ConsumerState<ParentMessagesScreen> {
  List<Map<String, dynamic>> _threads = [];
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
      final d = await ref.read(appProvider.notifier).authed('GET', 'parent/messages') as Map;
      _threads = (d['threads'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    ref.invalidate(parentUnreadProvider);
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          const RkHeader('Messages', subtitle: 'Messages between you and the school'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: _loading
                ? const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
                : _error != null
                    ? ErrorBox(_error!)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (_threads.isEmpty) const RkEmpty('No messages yet.', icon: Icons.mark_email_unread_outlined),
                        for (final th in _threads)
                          RkCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            onTap: () async {
                              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ParentThreadScreen(th)));
                              _load();
                            },
                            child: Row(children: [
                              RkTile(Icons.mail_outline, color: _n(th['unread']) > 0 ? cs.primary : cs.outline),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Expanded(
                                      child: Text('${th['subject']}'.isEmpty ? 'Message' : '${th['subject']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: t.titleSmall?.copyWith(fontWeight: _n(th['unread']) > 0 ? FontWeight.w800 : FontWeight.w600)),
                                    ),
                                    if (_n(th['unread']) > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(20)),
                                        child: Text('${th['unread']}', style: TextStyle(color: cs.onPrimary, fontSize: 11.5, fontWeight: FontWeight.w800)),
                                      ),
                                  ]),
                                  Text('${th['partner_name']}  |  ${_when(th['last_date'])}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                  const SizedBox(height: 2),
                                  Text('${th['last_from_me'] == true ? 'You: ' : ''}${th['last_message']}',
                                      maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                                ]),
                              ),
                            ]),
                          ),
                      ]),
          ),
        ]),
      ),
    );
  }
}

/// One conversation with a reply box.
class ParentThreadScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> thread;
  const ParentThreadScreen(this.thread, {super.key});

  @override
  ConsumerState<ParentThreadScreen> createState() => _ParentThreadScreenState();
}

class _ParentThreadScreenState extends ConsumerState<ParentThreadScreen> {
  final _reply = TextEditingController();
  List<Map<String, dynamic>> _msgs = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Map<String, String> get _q => {
        'partner_id': '${widget.thread['partner_id']}',
        'partner_type': '${widget.thread['partner_type']}',
        'subject': '${widget.thread['subject']}',
      };

  Future<void> _load() async {
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'parent/messages/thread', query: _q) as Map;
      _msgs = (d['messages'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(appProvider.notifier).authed('POST', 'parent/messages/reply', body: {..._q, 'body': text});
      _reply.clear();
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not send. Check your connection.')));
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(children: [
        RkHeader('${widget.thread['subject']}'.isEmpty ? 'Message' : '${widget.thread['subject']}', subtitle: '${widget.thread['partner_name']}'),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), children: [
                      for (final m in _msgs)
                        Align(
                          alignment: m['mine'] == true ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: m['mine'] == true ? cs.primary : cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${m['message']}', style: t.bodyMedium?.copyWith(color: m['mine'] == true ? cs.onPrimary : cs.onSurface)),
                              const SizedBox(height: 4),
                              Text(_when(m['date']), style: t.labelSmall?.copyWith(color: (m['mine'] == true ? cs.onPrimary : cs.onSurfaceVariant).withValues(alpha: 0.8))),
                            ]),
                          ),
                        ),
                    ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: _reply,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: 'Write a reply', border: OutlineInputBorder(borderRadius: BorderRadius.circular(22)), isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
