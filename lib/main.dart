import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/background_sync.dart';
import 'core/offline.dart';
import 'core/push.dart';
import 'core/state.dart';
import 'core/theme.dart';
import 'core/theme_mode.dart';
import 'core/version_gate.dart';
import 'screens/expired_screen.dart';
import 'screens/expired_home_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/widgets.dart';
import 'screens/school_code_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  // A screen that fails to draw shows what went wrong instead of a plain gray box.
  ErrorWidget.builder = (FlutterErrorDetails d) => Directionality(
        textDirection: TextDirection.ltr,
        child: Material(
          color: const Color(0xFFFFF4F4),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                'This screen could not be drawn.\n\nPlease send this text to support:\n\n${d.exceptionAsString()}\n\n'
                '${(d.stack?.toString() ?? '').split('\n').take(8).join('\n')}',
                style: const TextStyle(color: Color(0xFF7A1010), fontSize: 13),
              ),
            ),
          ),
        ),
      );
  startBackgroundServices(); // trusted clock and the background uploader; never blocks start-up
  runApp(ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs)],
    child: const RecordlyApp(),
  ));
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _when(DateTime t) {
  final h = t.hour.toString().padLeft(2, '0');
  final m = t.minute.toString().padLeft(2, '0');
  return '${t.day} ${_months[t.month - 1]}, $h:$m';
}

class RecordlyApp extends ConsumerStatefulWidget {
  const RecordlyApp({super.key});

  @override
  ConsumerState<RecordlyApp> createState() => _RecordlyAppState();
}

class _RecordlyAppState extends ConsumerState<RecordlyApp> with WidgetsBindingObserver {
  Timer? _timer;
  bool _onboarded = false;
  bool _splashDone = false; // the splash always stays up for a moment so it can be seen

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _onboarded = ref.read(prefsProvider).getBool('onboarded_v1') ?? false;
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _splashDone = true);
    });
    // Try to upload waiting changes soon after start, then every 45 seconds, and whenever the app comes back.
    Future.delayed(const Duration(seconds: 4), _tick);
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  void _tick() {
    if (!mounted) return;
    if (ref.read(appProvider).phase != Phase.ready) return;
    ref.read(syncProvider.notifier).flush();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    // Recordly blue until a school is chosen, then the school's own colour.
    final seed = app.school == null ? kBrandBlue : parseHexColor(app.school!.colorHex);
    final stale = ref.watch(staleProvider);
    // start push once the user is signed in
    ref.listen<AppState>(appProvider, (prev, next) {
      if (next.phase == Phase.ready && prev?.phase != Phase.ready) {
        ref.read(pushProvider.notifier).start();
      }
    });
    return MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      title: 'Recordly',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(seed, Brightness.light),
      darkTheme: buildTheme(seed, Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      builder: (context, child) {
        // Very large phone font settings made labels and drop-downs overflow; keep text readable but capped.
        final mq = MediaQuery.of(context);
        final body = MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.15)),
          child: child ?? const SizedBox.shrink(),
        );
        if (stale == null || app.phase != Phase.ready) return VersionGate(child: body);
        final cs = Theme.of(context).colorScheme;
        return VersionGate(child: Column(children: [
          Material(
            color: cs.tertiaryContainer,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(children: [
                  Icon(Icons.cloud_off, size: 18, color: cs.onTertiaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No connection. Showing information saved on ${_when(stale)}.',
                      style: TextStyle(fontSize: 12, color: cs.onTertiaryContainer),
                    ),
                  ),
                ]),
              ),
            ),
          ),
          Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: body)),
        ]));
      },
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        child: !_splashDone ? const _Splash(key: ValueKey('splash')) : switch (app.phase) {
          Phase.loading => const _Splash(key: ValueKey('splash')),
          Phase.needSchool => _onboarded
              ? const SchoolCodeScreen(key: ValueKey('code'))
              : OnboardingScreen(
                  key: const ValueKey('welcome'),
                  onDone: () {
                    ref.read(prefsProvider).setBool('onboarded_v1', true);
                    setState(() => _onboarded = true);
                  },
                ),
          Phase.needLogin => const LoginScreen(key: ValueKey('login')),
          Phase.ready => app.lock != null
              ? (app.lock?['audience'] == 'admin'
                  ? const ExpiredHomeScreen(key: ValueKey('expired_home'))
                  : const ExpiredScreen(key: ValueKey('expired')))
              : const HomeScreen(key: ValueKey('home')),
        },
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: BoxDecoration(gradient: brandGradient(cs)),
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 3),
              const BrandMark(size: 112),
              const SizedBox(height: 22),
              const Text('Recordly',
                  style: TextStyle(
                      color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('School Management App',
                  style: TextStyle(color: Colors.white70, fontSize: 15)),
              const Spacer(flex: 3),
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
              ),
              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }
}
