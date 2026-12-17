import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'settings_widgets.dart';
import 'widgets.dart';

Map<String, dynamic> _map(dynamic m) => Map<String, dynamic>.from(m as Map);

void _say(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

/// Standard header for the school settings screens: back tile, title, subtitle and a large faint icon.
Widget _ssHeader(BuildContext context, String title, String subtitle, IconData icon) {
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
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

/// Sends one test message through the platform mailer (the website's Email System page).
class EmailSettingsScreen extends ConsumerStatefulWidget {
  const EmailSettingsScreen({super.key});

  @override
  ConsumerState<EmailSettingsScreen> createState() => _EmailSettingsScreenState();
}

class _EmailSettingsScreenState extends ConsumerState<EmailSettingsScreen> {
  final _to = TextEditingController();
  bool _busy = false;
  String? _error, _ok;

  @override
  void dispose() {
    _to.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
      _ok = null;
    });
    try {
      final d = _map(await ref.read(appProvider.notifier).authed('POST', 'settings/email/test', body: {'to': _to.text.trim()}));
      _ok = 'Test email sent to ${d['sent_to']}. Check the inbox and the spam folder.';
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not send. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Email system')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Platform managed delivery', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('Your school\'s emails (welcome messages, receipts, password resets, notices) go out through the central Recordly mail network, '
                  'stamped with your school name as the sender. There is nothing to configure.', style: t.bodyMedium),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Text('Verify delivery', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(controller: _to, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Send a test to this email address')),
        const SizedBox(height: 12),
        if (_error != null) ErrorBox(_error!),
        if (_ok != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_ok!, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600))),
        FilledButton(onPressed: _busy ? null : _send, child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Send test email')),
      ]),
    );
  }
}

/// The login voice briefing preferences (the website's Voice Assistant page). The voice itself is chosen in the browser.
class VoiceSettingsScreen extends ConsumerStatefulWidget {
  const VoiceSettingsScreen({super.key});

  @override
  ConsumerState<VoiceSettingsScreen> createState() => _VoiceSettingsScreenState();
}

class _VoiceSettingsScreenState extends ConsumerState<VoiceSettingsScreen> {
  Map<String, dynamic> _d = {};
  bool _loading = true, _busy = false;
  String? _error;

  static const _topics = {
    'include_financials': 'Money collected and owing',
    'include_admissions': 'New admission requests',
    'include_leaves': 'Staff leave requests',
    'include_loans': 'Staff loan requests',
    'include_system_health': 'System health',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _d = _map(await ref.read(appProvider.notifier).authed('GET', 'settings/voice'));
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _d = _map(await ref.read(appProvider.notifier).authed('POST', 'settings/voice/save', body: _d));
      if (mounted) _say(context, 'Voice settings saved.');
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _slider(String key, String label) {
    final v = ((_d[key] as num?) ?? 1).toDouble().clamp(0.1, 2.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('$label: ${v.toStringAsFixed(1)}'),
      Slider(value: v, min: 0.1, max: 2.0, divisions: 19, onChanged: (x) => setState(() => _d[key] = x)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (_loading) return Scaffold(appBar: AppBar(title: const Text('Voice assistant')), body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('Voice assistant')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('The spoken briefing you hear when you sign in on the website. These settings are shared with the website. '
            'Choose the voice itself on the website, because each device has its own voices.', style: t.bodyMedium),
        const SizedBox(height: 8),
        if (_error != null) ErrorBox(_error!),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Play the welcome briefing'), value: (_d['is_enabled'] ?? 1) == 1, onChanged: (v) => setState(() => _d['is_enabled'] = v ? 1 : 0)),
        const Divider(),
        Text('What to include', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        for (final e in _topics.entries)
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(e.value), value: (_d[e.key] ?? 1) == 1, onChanged: (v) => setState(() => _d[e.key] = v ? 1 : 0)),
        const Divider(),
        _slider('voice_rate', 'Speed'),
        _slider('voice_pitch', 'Pitch'),
        _slider('voice_volume', 'Volume'),
        const SizedBox(height: 8),
        FilledButton(onPressed: _busy ? null : _save, child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save')),
      ]),
    );
  }
}

/// The public website's text settings (the website's Public Website page). Pictures, timeline and testimonials stay on the website.
class PublicWebsiteScreen extends ConsumerStatefulWidget {
  const PublicWebsiteScreen({super.key});

  @override
  ConsumerState<PublicWebsiteScreen> createState() => _PublicWebsiteScreenState();
}

class _PublicWebsiteScreenState extends ConsumerState<PublicWebsiteScreen> {
  static const _fields = <String, String>{
    'topbar_announcement': 'Announcement bar',
    'hero_title': 'Main heading',
    'hero_subtitle': 'Sub heading',
    'about_summary': 'About the school',
    'proprietor_name': 'Proprietor name',
    'proprietor_title': 'Proprietor title',
    'proprietor_message': 'Proprietor message',
    'admission_note': 'Admission note',
    'address': 'Address',
    'phone': 'Phone',
    'email': 'Email',
    'whatsapp_number': 'WhatsApp number',
    'whatsapp_message': 'WhatsApp first message',
    'facebook_url': 'Facebook link',
    'instagram_url': 'Instagram link',
    'twitter_url': 'X / Twitter link',
    'map_embed_url': 'Google Maps embed link',
  };
  static const _multi = {'about_summary', 'proprietor_message', 'address'};
  static const _flags = {
    'is_enabled': 'Show the public website',
    'admission_open': 'Admissions are open',
    'show_floating_whatsapp': 'Floating WhatsApp button',
    'show_mobile_action_bar': 'Mobile action bar',
  };

  final Map<String, TextEditingController> _c = {for (final k in _fields.keys) k: TextEditingController()};
  final Map<String, bool> _f = {for (final k in _flags.keys) k: false};
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _apply(Map<String, dynamic> d) {
    for (final k in _fields.keys) {
      _c[k]!.text = '${d[k] ?? ''}';
    }
    for (final k in _flags.keys) {
      _f[k] = (d[k] ?? 0) == 1;
    }
  }

  Future<void> _load() async {
    try {
      _apply(_map(await ref.read(appProvider.notifier).authed('GET', 'settings/website')));
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        for (final k in _fields.keys) k: _c[k]!.text.trim(),
        for (final k in _flags.keys) k: (_f[k] ?? false) ? 1 : 0,
      };
      _apply(_map(await ref.read(appProvider.notifier).authed('POST', 'settings/website/save', body: body)));
      if (mounted) _say(context, 'Website settings saved.');
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  static const _flagIcons = <String, IconData>{
    'is_enabled': Icons.language,
    'admission_open': Icons.school_outlined,
    'show_floating_whatsapp': Icons.chat_outlined,
    'show_mobile_action_bar': Icons.smartphone,
  };
  static const _fieldIcons = <String, IconData>{
    'address': Icons.location_on_outlined,
    'phone': Icons.phone_outlined,
    'email': Icons.mail_outline,
    'whatsapp_number': Icons.chat_bubble_outline,
    'whatsapp_message': Icons.sms_outlined,
    'admission_note': Icons.assignment_outlined,
    'facebook_url': Icons.facebook,
    'instagram_url': Icons.camera_alt_outlined,
    'twitter_url': Icons.alternate_email,
    'map_embed_url': Icons.map_outlined,
    'proprietor_name': Icons.person_outline,
    'proprietor_title': Icons.badge_outlined,
  };

  Widget _sec(IconData icon, String title, List<Widget> children) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: cs.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 12),
        ...children,
      ]),
    );
  }

  Widget _field(String k) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _c[k],
          minLines: _multi.contains(k) ? 3 : 1,
          maxLines: _multi.contains(k) ? 6 : 1,
          keyboardType: k == 'email' ? TextInputType.emailAddress : (k == 'phone' || k == 'whatsapp_number' ? TextInputType.phone : null),
          decoration: InputDecoration(
            labelText: _fields[k],
            prefixIcon: _fieldIcons[k] == null ? null : Icon(_fieldIcons[k], color: Theme.of(context).colorScheme.primary),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final header = _ssHeader(context, 'Public website', 'Manage your school\'s public website details', Icons.public);
    if (_loading) return Scaffold(body: Column(children: [header, const Expanded(child: Center(child: CircularProgressIndicator()))]));
    return Scaffold(
      body: Column(children: [
        header,
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), children: [
            if (_error != null) ErrorBox(_error!),
            _sec(Icons.desktop_windows_outlined, 'Website settings', [
              for (final e in _flags.entries)
                SwitchRow(
                  title: e.value,
                  subtitle: '',
                  icon: _flagIcons[e.key],
                  value: _f[e.key] ?? false,
                  onChanged: (v) => setState(() => _f[e.key] = v),
                ),
            ]),
            _sec(Icons.flag_outlined, 'Top of the page', [for (final k in ['topbar_announcement', 'hero_title', 'hero_subtitle']) _field(k)]),
            _sec(Icons.info_outline, 'About', [for (final k in ['about_summary', 'proprietor_name', 'proprietor_title', 'proprietor_message']) _field(k)]),
            _sec(Icons.contact_phone_outlined, 'Contact information', [
              for (final k in ['admission_note', 'address', 'phone', 'email', 'whatsapp_number', 'whatsapp_message']) _field(k),
            ]),
            _sec(Icons.share_outlined, 'Social links', [for (final k in ['facebook_url', 'instagram_url', 'twitter_url', 'map_embed_url']) _field(k)]),
            const Text(
              'Pictures, timeline, pillars, testimonials, pages and gallery are still edited on the website.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12),
            ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
              label: const Text('Save changes'),
            ),
          ),
        ),
      ]),
    );
  }
}
