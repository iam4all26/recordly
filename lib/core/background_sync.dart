import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trusted_time/trusted_time.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';
import 'models.dart';
import 'offline.dart';

const _kTaskName = 'recordly_upload_waiting';

/// Runs in the background, even when the app is closed: Android wakes it about every 15 minutes while the phone
/// has a connection. It uploads whatever is waiting in the offline queue (staff sign ins and sign outs, and the
/// other changes made without a connection).
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      return await uploadWaitingInBackground();
    } catch (_) {
      return false; // Android tries again later
    }
  });
}

/// What the trusted clock is doing, shown on the staff sign in screen so a problem can be seen instead of guessed.
String clockStatus = 'Starting';

/// Makes one attempt to get the tamper-checked time now (needs a connection). Returns true when it is available.
Future<bool> ensureTrustedClock() async {
  try {
    if (TrustedTime.isTrusted) {
      clockStatus = 'Verified';
      return true;
    }
    await TrustedTime.forceResync().timeout(const Duration(seconds: 8));
  } catch (e) {
    clockStatus = 'Not verified: ${e.toString().split('\n').first}';
  }
  try {
    if (TrustedTime.isTrusted) {
      clockStatus = 'Verified';
      return true;
    }
  } catch (_) {}
  if (!clockStatus.startsWith('Not verified')) clockStatus = 'Not verified yet: no time source answered';
  return false;
}

/// Called once from main(). Never throws and never delays the first screen.
void startBackgroundServices() {
  unawaited(() async {
    try {
      await TrustedTime.initialize(); // tamper-checked clock; uses the last saved anchor when there is no connection
      clockStatus = TrustedTime.isTrusted ? 'Verified' : 'Starting: waiting for the first time sync';
    } catch (e) {
      clockStatus = 'Could not start: ${e.toString().split('\n').first}';
    }
    try {
      if (Platform.isAndroid) {
        await Workmanager().initialize(backgroundDispatcher);
        await Workmanager().registerPeriodicTask(
          'recordly-upload-waiting',
          _kTaskName,
          frequency: const Duration(minutes: 15),
          constraints: Constraints(networkType: NetworkType.connected),
        );
      }
    } catch (_) {}
  }());
}

/// True when the work is finished (or there was nothing to do); false asks Android to try again later.
Future<bool> uploadWaitingInBackground() async {
  final p = await SharedPreferences.getInstance();
  await p.reload();
  final schoolRaw = p.getString('school_v1');
  final profileRaw = p.getString('profile_v1');
  if (schoolRaw == null || profileRaw == null) return true; // nobody is signed in
  final school = School.fromJson(Map<String, dynamic>.from(jsonDecode(schoolRaw) as Map));
  final profile = Map<String, dynamic>.from(jsonDecode(profileRaw) as Map);
  final scope = '${school.code}:${profile['type'] ?? ''}${profile['id'] ?? ''}';
  final qk = 'queue_v1|$scope';
  final fk = 'failed_v1|$scope';
  final queue = OfflineStore.loadList(p, qk);
  if (queue.isEmpty || school.apiBase.isEmpty) return true;
  final token = await const FlutterSecureStorage().read(key: 'token_v1');
  if (token == null) return true;
  if (!await OfflineStore.takeLock(p)) return false;
  var allDone = true;
  try {
    final api = ApiClient();
    final failed = OfflineStore.loadList(p, fk);
    while (queue.isNotEmpty) {
      final item = queue.first;
      try {
        await api.request(
          (item['method'] ?? 'POST').toString(),
          school.apiBase,
          item['path'].toString(),
          body: Map<String, dynamic>.from(item['body'] as Map),
          token: token,
        );
        queue.removeAt(0);
      } on ApiException catch (e) {
        if (e.isNetwork || e.isUnauthenticated) {
          allDone = false;
          break;
        }
        failed.add({'label': item['label'], 'message': e.message});
        queue.removeAt(0);
      } catch (_) {
        allDone = false;
        break;
      }
      await OfflineStore.saveList(p, qk, queue);
      await OfflineStore.saveList(p, fk, failed);
    }
  } finally {
    await OfflineStore.releaseLock(p);
  }
  return allDone;
}
