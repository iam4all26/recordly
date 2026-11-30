import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/offline.dart';
import 'core/push.dart';
import 'core/state.dart';
import 'core/theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/school_code_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    final seed = parseHexColor(app.school?.colorHex);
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
      builder: (context, child) {
        final body = child ?? const SizedBox.shrink();
        if (stale == null || app.phase != Phase.ready) return body;
        final cs = Theme.of(context).colorScheme;
        return Column(children: [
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
        ]);
      },
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: switch (app.phase) {
          Phase.loading => const _Splash(key: ValueKey('splash')),
          Phase.needSchool => const SchoolCodeScreen(key: ValueKey('code')),
          Phase.needLogin => const LoginScreen(key: ValueKey('login')),
          Phase.ready => const HomeScreen(key: ValueKey('home')),
        },
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
}
