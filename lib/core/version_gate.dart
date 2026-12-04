import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'state.dart';

/// Public address of the Super Admin version check (no sign-in needed).
const String kVersionCheckUrl = 'https://recordly.ng/super_admin/api/v1/app/version';
const String _kAppKey = 'school';
const String _kForcePref = 'vg_force_v1';
const String _kSnoozePref = 'vg_snooze_v1';
const Duration _kSnooze = Duration(hours: 24);
const Duration _kRecheck = Duration(minutes: 10);

class _Verdict {
  final String status; // up_to_date | optional | force
  final int latestBuild;
  final int minBuild;
  final String latestVersion;
  final String title;
  final String message;
  final String url;
  const _Verdict(this.status, this.latestBuild, this.minBuild, this.latestVersion, this.title, this.message, this.url);

  bool get isForce => status == 'force';
  bool get isOptional => status == 'optional';

  Map<String, dynamic> toJson() => {'b': latestBuild, 'm': minBuild, 'v': latestVersion, 't': title, 'x': message, 'u': url};

  static _Verdict forced(Map<String, dynamic> j) => _Verdict('force', (j['b'] as num?)?.toInt() ?? 0, (j['m'] as num?)?.toInt() ?? 0, '${j['v'] ?? ''}', '${j['t'] ?? ''}', '${j['x'] ?? ''}', '${j['u'] ?? ''}');
}

/// Wraps the whole app. Asks the server whether this build is current, and shows
/// either a dismissible "Update available" card or a blocking "Update required" screen.
class VersionGate extends ConsumerStatefulWidget {
  final Widget child;
  const VersionGate({super.key, required this.child});

  @override
  ConsumerState<VersionGate> createState() => _VersionGateState();
}

class _VersionGateState extends ConsumerState<VersionGate> with WidgetsBindingObserver {
  final Dio _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 12), receiveTimeout: const Duration(seconds: 12), validateStatus: (_) => true));
  _Verdict? _verdict;
  int _installed = 0;
  String _versionName = '';
  DateTime? _lastCheck;
  bool _checking = false;
  bool _hidden = false; // user tapped Later this session
  String? _fallbackLink; // shown when the phone could not open the store by itself
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check(first: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // A forced screen re-checks every time the app returns (the user may have just updated).
    final due = _lastCheck == null || DateTime.now().difference(_lastCheck!) > _kRecheck;
    if (due || (_verdict?.isForce ?? false)) _check();
  }

  Future<void> _check({bool first = false}) async {
    if (_checking || !(Platform.isAndroid || Platform.isIOS)) return;
    _checking = true;
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {}
    try {
      if (_installed == 0) {
        final info = await PackageInfo.fromPlatform();
        _installed = int.tryParse(info.buildNumber) ?? 0;
        _versionName = info.version;
      }
      final res = await _dio.get<String>(kVersionCheckUrl,
          queryParameters: {
            'app': _kAppKey,
            'platform': Platform.isIOS ? 'ios' : 'android',
            'build': _installed,
            'version': _versionName,
            'device': _deviceId(prefs),
            'school': ref.read(appProvider).school?.code ?? '',
          },
          options: Options(responseType: ResponseType.plain, headers: {'Accept': 'application/json'}));
      final j = jsonDecode(res.data ?? '');
      if (j is! Map || j['ok'] != true || j['data'] is! Map) throw Exception('bad reply');
      final d = Map<String, dynamic>.from(j['data'] as Map);
      final v = _Verdict(
        '${d['status']}',
        (d['latest_build'] as num?)?.toInt() ?? 0,
        (d['min_build'] as num?)?.toInt() ?? 0,
        '${d['latest_version'] ?? ''}',
        '${d['title'] ?? ''}',
        '${d['message'] ?? ''}',
        '${d['url'] ?? ''}',
      );
      _lastCheck = DateTime.now();
      if (v.isForce) {
        await prefs?.setString(_kForcePref, jsonEncode(v.toJson()));
      } else {
        await prefs?.remove(_kForcePref);
      }
      var show = true;
      if (v.isOptional) {
        final snoozed = prefs?.getString(_kSnoozePref) ?? '';
        final parts = snoozed.split('|');
        if (parts.length == 2 && parts[0] == '${v.latestBuild}') {
          final at = DateTime.tryParse(parts[1]);
          if (at != null && DateTime.now().difference(at) < _kSnooze) show = false;
        }
      }
      if (mounted) setState(() => _verdict = show ? v : null);
    } catch (_) {
      // No connection or a bad reply: let people in, unless a force update was already known and still applies.
      try {
        final raw = prefs?.getString(_kForcePref);
        if (raw != null) {
          final f = _Verdict.forced(Map<String, dynamic>.from(jsonDecode(raw) as Map));
          if (_installed > 0 && _installed < f.minBuild && mounted) setState(() => _verdict = f);
        }
      } catch (_) {}
    } finally {
      _checking = false;
    }
  }

  /// An anonymous random id for this install, only used to count how many phones run each build.
  String _deviceId(SharedPreferences? prefs) {
    try {
      var id = prefs?.getString('vg_device_v1');
      if (id == null || id.length < 16) {
        final r = Random.secure();
        id = List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
        prefs?.setString('vg_device_v1', id);
      }
      return id;
    } catch (_) {
      return '';
    }
  }

  /// Opens the store page. Some phones have no default browser set, so the Play Store app is tried first,
  /// then the web link in several ways. If everything fails the user is shown the link to copy.
  Future<void> _update() async {
    final u = _verdict?.url ?? '';
    final attempts = <Uri>[];
    if (Platform.isAndroid) {
      final id = RegExp(r'[?&]id=([A-Za-z0-9._]+)').firstMatch(u)?.group(1) ?? 'com.kainuwa.recordly';
      attempts.add(Uri.parse('market://details?id=$id'));
      attempts.add(Uri.parse('https://play.google.com/store/apps/details?id=$id'));
    }
    final given = Uri.tryParse(u);
    if (given != null && u.startsWith('http') && !attempts.contains(given)) attempts.add(given);
    for (final uri in attempts) {
      for (final mode in [LaunchMode.externalApplication, LaunchMode.platformDefault, LaunchMode.inAppBrowserView]) {
        try {
          if (await launchUrl(uri, mode: mode)) return;
        } catch (_) {}
      }
    }
    final link = attempts.isNotEmpty ? attempts.last.toString() : 'https://play.google.com/store/apps/details?id=com.kainuwa.recordly';
    if (mounted) setState(() => _fallbackLink = link);
  }

  Widget _fallbackPanel(ColorScheme cs, Color fg) {
    final link = _fallbackLink;
    if (link == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('This phone could not open the Play Store by itself. Open the Play Store, search for Recordly and tap Update, or copy the link below and open it in any browser.', textAlign: TextAlign.center, style: TextStyle(color: fg, fontSize: 13)),
        const SizedBox(height: 6),
        SelectableText(link, textAlign: TextAlign.center, style: TextStyle(color: fg, fontSize: 12)),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: link));
            if (mounted) setState(() => _copied = true);
          },
          icon: Icon(_copied ? Icons.check : Icons.copy, size: 18),
          label: Text(_copied ? 'Link copied' : 'Copy link'),
        ),
      ]),
    );
  }

  Future<void> _later() async {
    final v = _verdict;
    if (v == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSnoozePref, '${v.latestBuild}|${DateTime.now().toIso8601String()}');
    } catch (_) {}
    if (mounted) setState(() => _hidden = true);
  }

  @override
  Widget build(BuildContext context) {
    final v = _verdict;
    if (v == null || (v.isOptional && _hidden) || v.status == 'up_to_date') return widget.child;
    final cs = Theme.of(context).colorScheme;
    if (v.isForce) {
      final title = v.title.isEmpty ? 'Update required' : v.title;
      final msg = v.message.isEmpty ? 'This version of Recordly is no longer supported. Please update to continue.' : v.message;
      return Stack(fit: StackFit.expand, children: [
        widget.child,
        Positioned.fill(
          child: PopScope(
            canPop: false,
            child: Material(
              color: cs.surface,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Icon(Icons.system_update_alt, size: 72, color: cs.primary),
                    const SizedBox(height: 24),
                    Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Text(msg, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                    if (v.latestVersion.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Latest version: ${v.latestVersion}', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant))),
                    const SizedBox(height: 28),
                    FilledButton.icon(onPressed: _update, icon: const Icon(Icons.download), label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Update now'))),
                    _fallbackPanel(cs, cs.onSurfaceVariant),
                    const SizedBox(height: 8),
                    TextButton(onPressed: () => _check(), child: const Text('I have updated, check again')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]);
    }
    final title = v.title.isEmpty ? 'Update available' : v.title;
    return Stack(fit: StackFit.expand, children: [
      widget.child,
      Positioned(
        left: 12,
        right: 12,
        bottom: 12,
        child: SafeArea(
          child: Material(
            elevation: 6,
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.system_update_alt, color: cs.onPrimaryContainer),
                  const SizedBox(width: 10),
                  Expanded(child: Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: cs.onPrimaryContainer))),
                ]),
                if (v.message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(v.message, style: TextStyle(color: cs.onPrimaryContainer))),
                _fallbackPanel(cs, cs.onPrimaryContainer),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(onPressed: _later, child: Text('Later', style: TextStyle(color: cs.onPrimaryContainer))),
                  FilledButton(onPressed: _update, child: const Text('Update')),
                ]),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}
