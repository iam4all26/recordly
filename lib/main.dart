import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

class RecordlyApp extends ConsumerWidget {
  const RecordlyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final seed = parseHexColor(app.school?.colorHex);
    return MaterialApp(
      title: 'Recordly',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(seed, Brightness.light),
      darkTheme: buildTheme(seed, Brightness.dark),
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
