import 'dart:typed_data';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Real phone notifications (status-bar icon, sound, vibration, pop-up) through one high-importance channel.
/// The server names the same channel ("recordly_alerts") in every push, so a notice that arrives while the app
/// is closed or in the background uses it too. A notice that arrives while the app is open is shown through here.
class Alerts {
  static const channelId = 'recordly_alerts';
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static int _next = 1;

  static bool get ready => _ready;

  static Future<void> init() async {
    if (_ready) return;
    try {
      await _plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(AndroidNotificationChannel(
        channelId,
        'Recordly alerts',
        description: 'Requests, approvals and messages from your school',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 300, 150, 300]),
      ));
      await android?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  /// Shows a notice now. Returns false when it could not be shown (the caller then falls back to an in-app message).
  static Future<bool> show(String title, String body) async {
    if (!_ready) await init();
    if (!_ready) return false;
    try {
      _next = _next >= 2000000000 ? 1 : _next + 1;
      await _plugin.show(
        _next,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            'Recordly alerts',
            channelDescription: 'Requests, approvals and messages from your school',
            importance: Importance.max,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
            icon: '@mipmap/ic_launcher',
            styleInformation: BigTextStyleInformation(body),
          ),
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
