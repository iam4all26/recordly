import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'alerts.dart';
import 'state.dart';

/// Lets a notice that arrives while the app is open appear on whatever screen is showing.
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class PushInfo {
  final bool ready; // Firebase started and the phone has a token
  final bool blocked; // the user refused the notification permission
  final String message;
  const PushInfo({this.ready = false, this.blocked = false, this.message = 'Not started yet.'});
}

final pushProvider = NotifierProvider<PushController, PushInfo>(PushController.new);

/// Starts Firebase Cloud Messaging with the four values in assets/firebase_config.json,
/// asks for permission, and gives the phone's token to the server.
class PushController extends Notifier<PushInfo> {
  bool _started = false;

  @override
  PushInfo build() => const PushInfo();

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      final cfg = jsonDecode(await rootBundle.loadString('assets/firebase_config.json')) as Map<String, dynamic>;
      final apiKey = (cfg['apiKey'] ?? '').toString().trim();
      final appId = (cfg['appId'] ?? '').toString().trim();
      final sender = (cfg['messagingSenderId'] ?? '').toString().trim();
      final project = (cfg['projectId'] ?? '').toString().trim();
      if (apiKey.isEmpty || appId.isEmpty || sender.isEmpty || project.isEmpty) {
        state = const PushInfo(message: 'Push notifications are not set up in this build yet.');
        return;
      }
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: FirebaseOptions(apiKey: apiKey, appId: appId, messagingSenderId: sender, projectId: project),
        );
      }
      await Alerts.init();
      final fm = FirebaseMessaging.instance;
      final perm = await fm.requestPermission();
      final blocked = perm.authorizationStatus == AuthorizationStatus.denied;
      final ctrl = ref.read(appProvider.notifier);
      final token = await fm.getToken();
      if (token != null) await ctrl.registerPushToken(token);
      fm.onTokenRefresh.listen((t) => ctrl.registerPushToken(t));
      FirebaseMessaging.onMessage.listen(_onForeground);
      state = PushInfo(
        ready: token != null,
        blocked: blocked,
        message: blocked
            ? 'Notifications are blocked for this app. Allow them in the phone settings.'
            : (token != null ? 'Notifications are on for this phone.' : 'Could not get a token from Firebase.'),
      );
    } catch (e) {
      _started = false;
      state = PushInfo(message: 'Push could not start: $e');
    }
  }

  void _onForeground(RemoteMessage m) {
    final n = m.notification;
    if (n == null) return;
    Alerts.show(n.title ?? 'Recordly', n.body ?? '').then((shown) {
      if (shown) return;
      final text = [if ((n.title ?? '').isNotEmpty) n.title!, if ((n.body ?? '').isNotEmpty) n.body!].join('\n');
      scaffoldMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 6)));
    });
  }
}
