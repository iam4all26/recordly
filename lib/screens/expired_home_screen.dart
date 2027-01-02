import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'hubs.dart';
import 'school_switch_overlay.dart';
import 'expired_screen.dart';
import 'widgets.dart';

/// What the ADMIN of an expired school sees instead of the home screen: every hub is locked, and there are two ways out,
/// Renew (opens the subscription screen) and Switch school (when the admin has linked other schools).
/// Everyone else in an expired school still sees the plain lock screen (expired_screen.dart).
class ExpiredHomeScreen extends ConsumerStatefulWidget {
  const ExpiredHomeScreen({super.key});

  @override
  ConsumerState<ExpiredHomeScreen> createState() => _ExpiredHomeScreenState();
}

class _ExpiredHomeScreenState extends ConsumerState<ExpiredHomeScreen> {
  List<Map<String, dynamic>> _linked = [];
  bool _busy = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    _loadLinked();
  }

  Future<void> _loadLinked() async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'schools/linked') as Map);
      if (!mounted) return;
      setState(() => _linked = ((d['linked'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (_) {
      // no list means no Switch button; Renew still works
    }
  }

  Future<void> _recheck() async {
    setState(() {
      _busy = true;
      _note = null;
    });
    await ref.read(appProvider.notifier).checkSubscription();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ref.read(appProvider).lock != null) _note = 'The subscription is still not active.';
    });
  }

  void _renew() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ExpiredScreen(asPage: true)));

  Future<void> _pickSchool() async {
    final pick = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(alignment: Alignment.centerLeft, child: Text('Switch school', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          ),
          for (final s in _linked)
            ListTile(
              leading: CircleAvatar(child: Text('${s['name']}'.isEmpty ? '?' : '${s['name']}'[0].toUpperCase())),
              title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${s['code']}.recordly.ng'),
              onTap: () => Navigator.pop(c, s),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (pick == null || !mounted) return;
    final err = await switchSchoolAnimated(context, ref, code: '${pick['code']}', name: '${pick['name']}');
    if (err != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
    }
  }

  void _locked(String feature) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) {
        final cs = Theme.of(c).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.lock_clock, size: 44, color: cs.error),
              const SizedBox(height: 10),
              const Text('Subscription expired', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text('$feature is locked until this school renews its plan. Your data is safe and nothing has been deleted.', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, height: 1.35)),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                  onPressed: () {
                    Navigator.pop(c);
                    _renew();
                  },
                  icon: const Icon(Icons.autorenew),
                  label: const Text('Renew'),
                ),
              ),
              if (_linked.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                    onPressed: () {
                      Navigator.pop(c);
                      _pickSchool();
                    },
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Switch school'),
                  ),
                ),
              ],
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final lock = app.lock ?? const <String, dynamic>{};
    final cs = Theme.of(context).colorScheme;
    final school = (app.school?.name ?? '').isNotEmpty ? app.school!.name : 'This school';
    final when = '${lock['expires_label'] ?? ''}';
    final trial = lock['trial'] == true;
    final hubs = <Hub>[...adminHubs, reportsHub, cbtHub];
    return Scaffold(
      appBar: AppBar(
        title: Text(school, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(onPressed: () => ref.read(appProvider.notifier).logout(), child: const Text('Sign out')),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _recheck();
          await _loadLinked();
        },
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            color: cs.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.lock_clock, color: cs.onErrorContainer),
                  const SizedBox(width: 10),
                  Expanded(child: Text(trial ? 'Your free trial has ended' : 'Subscription expired', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cs.onErrorContainer))),
                ]),
                const SizedBox(height: 8),
                Text(
                  '$school ${when.isEmpty ? 'has no active subscription' : 'expired on $when'}. Renew the plan to open the app again. Your data is safe and nothing has been deleted.',
                  style: TextStyle(color: cs.onErrorContainer, height: 1.35),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: _renew,
                      icon: const Icon(Icons.autorenew),
                      label: const Text('Renew'),
                    ),
                  ),
                  if (_linked.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                        onPressed: _pickSchool,
                        icon: const Icon(Icons.swap_horiz),
                        label: const Text('Switch school'),
                      ),
                    ),
                  ],
                ]),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _busy ? null : _recheck,
                    icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh),
                    label: const Text('I have renewed, check again'),
                  ),
                ),
                if (_note != null) Text(_note!, style: TextStyle(color: cs.onErrorContainer, fontSize: 13)),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < hubs.length; i++)
            Card(
              child: ListTile(
                leading: Opacity(opacity: 0.45, child: ColorTile(hubs[i].icon, color: accentAt(i), size: 44)),
                title: Text(hubs[i].title, style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface.withValues(alpha: 0.6))),
                subtitle: Text(hubs[i].subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: Icon(Icons.lock_outline, color: cs.error),
                onTap: () => _locked(hubs[i].title),
              ),
            ),
        ]),
      ),
    );
  }
}
