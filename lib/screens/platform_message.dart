import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/state.dart';
import 'notifications_screen.dart';
import 'staff_rules_screen.dart';

/// Messages from the platform (Super Admin) to the school admin. Shown on the admin's home as coloured cards.
/// A "must read" message opens by itself once, and its button stays locked for a few seconds.
final platformMessagesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  try {
    final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'platform-messages') as Map);
    return ((d['messages'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return const [];
  }
});

Color _color(String t) {
  switch (t) {
    case 'danger':
      return const Color(0xFFD33F3F);
    case 'warning':
      return const Color(0xFFD99A00);
    case 'success':
      return const Color(0xFF1E9E6A);
    default:
      return const Color(0xFF2F6FDE);
  }
}

IconData _icon(String t) {
  switch (t) {
    case 'danger':
      return Icons.error_outline;
    case 'warning':
      return Icons.warning_amber_rounded;
    case 'success':
      return Icons.check_circle_outline;
    default:
      return Icons.info_outline;
  }
}

class PlatformNotice extends ConsumerStatefulWidget {
  const PlatformNotice({super.key});

  @override
  ConsumerState<PlatformNotice> createState() => _PlatformNoticeState();
}

class _PlatformNoticeState extends ConsumerState<PlatformNotice> {
  bool _autoShown = false;

  Future<void> _open(Map<String, dynamic> m) async {
    await showDialog<void>(context: context, barrierDismissible: m['must_read'] != true, builder: (c) => _MessageDialog(msg: m, parent: context));
    try {
      await ref.read(appProvider.notifier).authed('POST', 'platform-messages/read', body: {'id': m['id']});
    } catch (_) {}
    ref.invalidate(platformMessagesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(platformMessagesProvider).valueOrNull ?? const <Map<String, dynamic>>[];
    if (list.isEmpty) return const SizedBox.shrink();
    if (!_autoShown) {
      final must = list.where((m) => m['must_read'] == true).toList();
      if (must.isNotEmpty) {
        _autoShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _open(must.first);
        });
      }
    }
    return Column(children: [
      for (final m in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: _color('${m['type']}').withValues(alpha: 0.14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: _color('${m['type']}').withValues(alpha: 0.6))),
            child: ListTile(
              onTap: () => _open(m),
              leading: Icon(_icon('${m['type']}'), color: _color('${m['type']}')),
              title: Text('${m['title']}', style: TextStyle(fontWeight: FontWeight.w700, color: _color('${m['type']}'))),
              subtitle: Text('${m['message']}', maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
        ),
    ]);
  }
}

class _MessageDialog extends StatefulWidget {
  final Map<String, dynamic> msg;
  final BuildContext parent;
  const _MessageDialog({required this.msg, required this.parent});

  @override
  State<_MessageDialog> createState() => _MessageDialogState();
}

class _MessageDialogState extends State<_MessageDialog> {
  late int _left;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _left = widget.msg['must_read'] == true ? ((widget.msg['min_reading_time'] as num?)?.toInt() ?? 0) : 0;
    if (_left > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _left--);
        if (_left <= 0) t.cancel();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _link() async {
    final m = widget.msg;
    if (m['link_kind'] == 'url') {
      final u = Uri.tryParse('${m['link_url']}');
      if (u != null && u.scheme == 'https') await launchUrl(u, mode: LaunchMode.externalApplication);
    } else if (m['link_kind'] == 'app') {
      Widget? w;
      if (m['app_screen'] == 'rules') w = const StaffRulesScreen();
      if (m['app_screen'] == 'notifications') w = const NotificationsScreen();
      if (w != null && widget.parent.mounted) {
        final screen = w;
        Navigator.of(widget.parent).push(MaterialPageRoute(builder: (_) => screen));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.msg;
    final color = _color('${m['type']}');
    final hasLink = m['link_kind'] == 'url' || m['link_kind'] == 'app';
    return AlertDialog(
      icon: Icon(_icon('${m['type']}'), color: color, size: 34),
      title: Text('${m['title']}', textAlign: TextAlign.center, style: TextStyle(color: color, fontSize: 19, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(child: Text('${m['message']}')),
      actionsOverflowDirection: VerticalDirection.down,
      actions: [
        if (hasLink) TextButton(onPressed: _link, child: Text('${m['link_text']}'.isEmpty ? 'Open' : '${m['link_text']}')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color, minimumSize: const Size(120, 44)),
          onPressed: _left > 0 ? null : () => Navigator.pop(context),
          child: Text(_left > 0 ? 'Please read (${_left}s)' : 'Got it'),
        ),
      ],
    );
  }
}
