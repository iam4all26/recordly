import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/push.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

/// Push status and a test button for every staff member; admins can also send a notice to staff.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  List<Map<String, dynamic>> _audiences = [];
  String? _audience;
  bool _testing = false;
  bool _sending = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);
  bool get _isAdmin => ref.read(appProvider).profile?.isAdmin ?? false;

  @override
  void initState() {
    super.initState();
    if (_isAdmin) _loadAudiences();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _loadAudiences() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'push/audiences') as Map);
      _audiences = ((d['audiences'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (_audiences.isNotEmpty) _audience = _audiences.first['key'].toString();
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() {});
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'push/test', body: {}) as Map);
      final devices = (d['devices'] as num?)?.toInt() ?? 0;
      _snack(devices == 0
          ? 'Queued, but no phone is registered for your account yet. Check the status above.'
          : 'Queued. It should arrive within a minute.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _testing = false);
  }

  Future<void> _send() async {
    final title = _title.text.trim();
    final body = _body.text.trim();
    if (_audience == null || title.isEmpty || body.isEmpty) {
      setState(() => _error = 'Choose who to send to, and enter a title and a message.');
      return;
    }
    final aud = _audiences.firstWhere((a) => a['key'] == _audience, orElse: () => {'label': '', 'count': 0});
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Send notification?'),
        content: Text('Send "$title" to ${aud['label']} (${aud['count']} ${aud['count'] == 1 ? 'person' : 'people'})?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'push/send',
          body: {'audience': _audience, 'title': title, 'body': body}) as Map);
      _title.clear();
      _body.clear();
      _snack('Queued for ${d['queued']} ${d['queued'] == 1 ? 'person' : 'people'}. They get it within a minute.');
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final push = ref.watch(pushProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
      RkHeader('Notifications', subtitle: 'Alerts on this phone', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.notifications_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        RkCard(
          margin: EdgeInsets.zero,
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: AccentIcon(
                push.ready && !push.blocked ? Icons.notifications_active : Icons.notifications_off,
                color: push.ready && !push.blocked ? Colors.green.shade600 : cs.outline,
                size: 42),
            title: Text(push.ready && !push.blocked ? 'On for this phone' : 'Not active'),
            subtitle: Text(push.message),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _testing ? null : _test,
          icon: const Icon(Icons.send),
          label: _testing ? const Text('Sending') : const Text('Send a test to this phone'),
        ),
        if (_isAdmin) ...[
          const SizedBox(height: 28),
          Text('Send a notification to staff', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          PickField<String>(
            value: _audience,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Send to'),
            items: [
              for (final a in _audiences)
                DropdownMenuItem(value: a['key'].toString(), child: Text('${a['label']} (${a['count']})')),
            ],
            onChanged: _sending ? null : (v) => setState(() => _audience = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            enabled: !_sending,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _body,
            enabled: !_sending,
            maxLength: 400,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Message'),
          ),
          if (_error != null) ...[const SizedBox(height: 12), ErrorBox(_error!)],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('Send notification'),
          ),
        ],
      ])),
      ]),
    );
  }
}
