import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'state.dart';

/// Set while a screen is showing saved information because the phone could not reach the server.
final staleProvider = StateProvider<DateTime?>((ref) => null);

class CacheHit {
  final DateTime time;
  final dynamic data;
  const CacheHit(this.time, this.data);
}

/// Saved copies of lists and a queue of changes made without a connection.
/// Everything is kept per school and per signed-in user, and saved copies are erased when the user signs out.
class OfflineStore {
  static const _idx = 'cache_idx_v1';
  static const _max = 150;

  static String scopeOf(AppState s) {
    final raw = s.profile?.raw ?? const <String, dynamic>{};
    return '${s.school?.code ?? ''}:${raw['type'] ?? ''}${raw['id'] ?? ''}';
  }

  static String cacheKey(AppState s, String path, Map<String, dynamic>? q) {
    final keys = (q ?? const <String, dynamic>{}).keys.toList()..sort();
    final qs = keys.map((k) => '$k=${q![k]}').join('&');
    return 'c1|${scopeOf(s)}|$path?$qs';
  }

  static String queueKey(AppState s) => 'queue_v1|${scopeOf(s)}';

  /// A two-minute lock shared by the app and the background worker, so a waiting record is never uploaded twice.
  static const _lockKey = 'sync_lock_v1';
  static Future<bool> takeLock(SharedPreferences p) async {
    try {
      await p.reload();
      final t = p.getInt(_lockKey) ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - t < 120000 && t <= now) return false;
      await p.setInt(_lockKey, now);
    } catch (_) {}
    return true;
  }

  static Future<void> releaseLock(SharedPreferences p) async {
    try {
      await p.remove(_lockKey);
    } catch (_) {}
  }
  static String failedKey(AppState s) => 'failed_v1|${scopeOf(s)}';

  static Future<void> putCache(SharedPreferences p, String key, dynamic data) async {
    try {
      await p.setString(key, jsonEncode({'t': DateTime.now().millisecondsSinceEpoch, 'd': data}));
      final idx = (p.getStringList(_idx) ?? <String>[]).where((k) => k != key).toList()..add(key);
      while (idx.length > _max) {
        await p.remove(idx.removeAt(0));
      }
      await p.setStringList(_idx, idx);
    } catch (_) {}
  }

  static CacheHit? getCache(SharedPreferences p, String key) {
    try {
      final s = p.getString(key);
      if (s == null) return null;
      final m = jsonDecode(s) as Map<String, dynamic>;
      return CacheHit(DateTime.fromMillisecondsSinceEpoch((m['t'] as num).toInt()), m['d']);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearCache(SharedPreferences p) async {
    try {
      for (final k in (p.getStringList(_idx) ?? const <String>[])) {
        await p.remove(k);
      }
      await p.remove(_idx);
    } catch (_) {}
  }

  static List<Map<String, dynamic>> loadList(SharedPreferences p, String key) {
    try {
      final s = p.getString(key);
      if (s == null) return [];
      return (jsonDecode(s) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveList(SharedPreferences p, String key, List<Map<String, dynamic>> list) async {
    if (list.isEmpty) {
      await p.remove(key);
    } else {
      await p.setString(key, jsonEncode(list));
    }
  }

  /// Adds a change to the queue. A newer change for the same class and day (or subject) replaces the older one.
  static Future<void> enqueue(SharedPreferences p, AppState s, Map<String, dynamic> item) async {
    final list = loadList(p, queueKey(s)).where((e) => e['key'] != item['key']).toList()..add(item);
    await saveList(p, queueKey(s), list);
  }
}

class SyncInfo {
  final int pending;
  final List<Map<String, dynamic>> failed;
  final bool syncing;
  const SyncInfo({this.pending = 0, this.failed = const [], this.syncing = false});
}

final syncProvider = NotifierProvider<SyncController, SyncInfo>(SyncController.new);

class SyncController extends Notifier<SyncInfo> {
  @override
  SyncInfo build() {
    final app = ref.watch(appProvider);
    final p = ref.read(prefsProvider);
    return SyncInfo(
      pending: OfflineStore.loadList(p, OfflineStore.queueKey(app)).length,
      failed: OfflineStore.loadList(p, OfflineStore.failedKey(app)),
    );
  }

  /// Uploads queued changes in order. Stops quietly when there is still no connection.
  Future<void> flush() async {
    if (state.syncing) return;
    final app = ref.read(appProvider);
    if (app.phase != Phase.ready) return;
    final p = ref.read(prefsProvider);
    if (!await OfflineStore.takeLock(p)) return;
    try {
      await _flushLocked(app, p);
    } finally {
      await OfflineStore.releaseLock(p);
    }
  }

  Future<void> _flushLocked(AppState app, SharedPreferences p) async {
    final qk = OfflineStore.queueKey(app);
    final fk = OfflineStore.failedKey(app);
    final queue = OfflineStore.loadList(p, qk);
    if (queue.isEmpty) return;
    final failed = OfflineStore.loadList(p, fk);
    state = SyncInfo(pending: queue.length, failed: failed, syncing: true);
    final ctrl = ref.read(appProvider.notifier);
    while (queue.isNotEmpty) {
      final item = queue.first;
      try {
        await ctrl.authed(
          (item['method'] ?? 'POST').toString(),
          item['path'].toString(),
          body: Map<String, dynamic>.from(item['body'] as Map),
        );
        queue.removeAt(0);
      } on ApiException catch (e) {
        if (e.isNetwork || e.isUnauthenticated) break;
        failed.add({'label': item['label'], 'message': e.message});
        queue.removeAt(0);
      } catch (_) {
        break;
      }
      await OfflineStore.saveList(p, qk, queue);
      await OfflineStore.saveList(p, fk, failed);
    }
    state = SyncInfo(pending: queue.length, failed: failed, syncing: false);
  }

  Future<void> dismissFailed(int index) async {
    final app = ref.read(appProvider);
    final p = ref.read(prefsProvider);
    final failed = [...state.failed];
    if (index < 0 || index >= failed.length) return;
    failed.removeAt(index);
    await OfflineStore.saveList(p, OfflineStore.failedKey(app), failed);
    state = SyncInfo(pending: state.pending, failed: failed, syncing: state.syncing);
  }
}
