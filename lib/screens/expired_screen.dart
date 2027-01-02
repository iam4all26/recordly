import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/state.dart';
import 'subscription_screen.dart';

/// Shown instead of the home screen when the school's subscription has expired.
/// The wording changes with who is signed in: admins get renew and contact options, everyone else a plain message.
class ExpiredScreen extends ConsumerStatefulWidget {
  const ExpiredScreen({super.key, this.asPage = false});

  /// true when opened from the admin's locked home (adds a back arrow and closes itself once renewed)
  final bool asPage;

  @override
  ConsumerState<ExpiredScreen> createState() => _ExpiredScreenState();
}

class _ExpiredScreenState extends ConsumerState<ExpiredScreen> {
  bool _busy = false;
  String? _note;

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
    if (ref.read(appProvider).lock == null && widget.asPage && mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Future<void> _open(String url, String fallbackText) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) {
      await Clipboard.setData(ClipboardData(text: fallbackText));
      if (mounted) setState(() => _note = 'Could not open it on this phone. Copied: $fallbackText');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final lock = app.lock ?? const <String, dynamic>{};
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final audience = '${lock['audience'] ?? 'staff'}';
    final admin = audience == 'admin';
    final school = (app.school?.name ?? '').isNotEmpty ? app.school!.name : 'This school';
    final when = '${lock['expires_label'] ?? ''}';
    final trial = lock['trial'] == true;
    final contact = lock['contact'] is Map ? Map<String, dynamic>.from(lock['contact'] as Map) : const <String, dynamic>{};
    final wa = '${contact['whatsapp'] ?? ''}';
    final phone = '${contact['phone'] ?? ''}';
    final mail = '${contact['email'] ?? ''}';
    final renew = '${lock['renew_url'] ?? ''}';

    late final String title;
    late final String body;
    if (admin) {
      title = trial ? 'Your free trial has ended' : 'Subscription expired';
      body = '$school ${when.isEmpty ? 'has no active subscription' : 'expired on $when'}. Renew the plan to open the app again. Your data is safe and nothing has been deleted.';
    } else if (audience == 'parent') {
      title = 'Service unavailable';
      body = 'The school portal is not available right now. Please contact $school directly for more information.';
    } else if (audience == 'student') {
      title = 'Service unavailable';
      body = 'Recordly is not available for $school right now. Please speak to your teacher or the school office.';
    } else {
      title = 'Access paused';
      body = 'The subscription for $school has expired, so the app is paused. Please contact the school administrator or the bursar to have it renewed.';
    }

    return Scaffold(
      appBar: widget.asPage ? AppBar(title: const Text('Renew subscription')) : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Icon(admin ? Icons.lock_clock : Icons.pause_circle_outline, size: 72, color: cs.error),
                const SizedBox(height: 22),
                Text(title, textAlign: TextAlign.center, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Text(body, textAlign: TextAlign.center, style: tt.bodyLarge),
                const SizedBox(height: 28),
                if (admin) ...[
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
                    icon: const Icon(Icons.autorenew),
                    label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Renew subscription')),
                  ),
                  if (renew.isNotEmpty && renew != 'null') ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _open(renew, renew),
                      icon: const Icon(Icons.open_in_browser),
                      label: const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Renew on the website')),
                    ),
                  ],
                  if (wa.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _open('https://wa.me/$wa', '+$wa'),
                      icon: const Icon(Icons.chat_outlined),
                      label: const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Contact support on WhatsApp')),
                    ),
                  ],
                  if (phone.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _open('tel:$phone', phone),
                      icon: const Icon(Icons.call_outlined),
                      label: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('Call $phone')),
                    ),
                  ],
                  if (mail.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _open('mailto:$mail', mail),
                      icon: const Icon(Icons.mail_outline),
                      label: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(mail)),
                    ),
                  ],
                  const SizedBox(height: 10),
                ],
                TextButton.icon(
                  onPressed: _busy ? null : _recheck,
                  icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh),
                  label: Text(admin ? 'I have renewed, check again' : 'Check again'),
                ),
                if (_note != null)
                  Padding(padding: const EdgeInsets.only(top: 6), child: Text(_note!, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13))),
                const SizedBox(height: 14),
                TextButton(
                  onPressed: () => ref.read(appProvider.notifier).logout(),
                  child: const Text('Sign out'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
