import 'downloads.dart';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'models.dart';
import 'offline.dart';

enum Phase { loading, needSchool, needLogin, ready }

class AppState {
  final Phase phase;
  final School? school;
  final Profile? profile;
  final String? notice;
  /// Set when the school's subscription has expired: the app shows the locked screen instead of the home screen.
  final Map<String, dynamic>? lock;
  /// The school's plan ('basic', 'standard', 'premium'), or '' until the app has asked the server.
  final String plan;

  const AppState({required this.phase, this.school, this.profile, this.notice, this.lock, this.plan = ''});

  AppState copyWith({
    Phase? phase,
    School? school,
    Profile? profile,
    String? notice,
    bool clearSchool = false,
    bool clearProfile = false,
    bool clearNotice = false,
    Map<String, dynamic>? lock,
    bool clearLock = false,
    String? plan,
  }) =>
      AppState(
        phase: phase ?? this.phase,
        school: clearSchool ? null : (school ?? this.school),
        profile: clearProfile ? null : (profile ?? this.profile),
        notice: clearNotice ? null : (notice ?? this.notice),
        lock: clearLock ? null : (lock ?? this.lock),
        plan: plan ?? this.plan,
      );
}

final prefsProvider =
    Provider<SharedPreferences>((ref) => throw UnimplementedError('prefs'));
final apiProvider = Provider<ApiClient>((ref) => ApiClient());
final appProvider = NotifierProvider<AppController, AppState>(AppController.new);

/// Steps the admin still has to finish on the website (needs a signed-in user).
final setupStatusProvider = FutureProvider.autoDispose<SetupStatus>((ref) async {
  ref.watch(appProvider.select((s) => s.school?.code)); // a different school means fresh data
  final ctrl = ref.read(appProvider.notifier);
  final data = await ctrl.authed('GET', 'setup-status');
  return SetupStatus.fromJson(Map<String, dynamic>.from(data as Map));
});

class AppController extends Notifier<AppState> {
  static const _kSchool = 'school_v1';
  static const _kProfile = 'profile_v1';
  static const _kDeviceId = 'device_id_v1';
  static const _kToken = 'token_v1';

  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  String? _token;

  SharedPreferences get _prefs => ref.read(prefsProvider);
  ApiClient get _api => ref.read(apiProvider);

  @override
  AppState build() {
    Future.microtask(_boot);
    return AppState(phase: Phase.loading, school: _readSchool());
  }

  // ---------- storage helpers ----------

  School? _readSchool() {
    try {
      final s = _prefs.getString(_kSchool);
      if (s == null) return null;
      final sc = School.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));
      return sc.apiBase.isEmpty ? null : sc;
    } catch (_) {
      return null;
    }
  }

  Profile? _readProfile() {
    try {
      final s = _prefs.getString(_kProfile);
      if (s == null) return null;
      return Profile(Map<String, dynamic>.from(jsonDecode(s) as Map));
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveSchool(School s) =>
      _prefs.setString(_kSchool, jsonEncode(s.toJson()));

  Future<void> _saveProfile(Map<String, dynamic> raw) =>
      _prefs.setString(_kProfile, jsonEncode(raw));

  String _deviceId() {
    var id = _prefs.getString(_kDeviceId);
    if (id == null) {
      final r = Random.secure();
      id = List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
      _prefs.setString(_kDeviceId, id);
    }
    return id;
  }

  Future<void> _clearSession() async {
    await OfflineStore.clearCache(_prefs);
    _token = null;
    try {
      await _secure.delete(key: _kToken);
    } catch (_) {}
    await _prefs.remove(_kProfile);
  }

  // ---------- start up ----------

  Future<void> _boot() async {
    final school = state.school;
    if (school == null) {
      state = state.copyWith(phase: Phase.needSchool);
      return;
    }
    try {
      _token = await _secure.read(key: _kToken);
    } catch (_) {
      _token = null;
    }
    if (_token == null) {
      state = state.copyWith(phase: Phase.needLogin);
      _refreshBranding();
      return;
    }
    final cached = _readProfile();
    if (cached != null) {
      state = state.copyWith(phase: Phase.ready, profile: cached);
      _refreshBranding();
      await refreshProfile();
      return;
    }
    try {
      await refreshProfile(throwOnError: true);
      _refreshBranding();
    } catch (_) {
      state = state.copyWith(
        phase: Phase.needLogin,
        notice: 'Please sign in again.',
      );
    }
  }

  Future<void> _refreshBranding() async {
    final s = state.school;
    if (s == null) return;
    try {
      final d = await _api.request('GET', s.apiBase, 'branding');
      if (d is Map) {
        final updated = _applyBranding(s, Map<String, dynamic>.from(d));
        await _saveSchool(updated);
        if (state.school?.code == s.code) state = state.copyWith(school: updated);
      }
    } catch (_) {}
  }

  /// Used right after the admin saves a new school colour, so the app changes colour straight away.
  Future<void> applyThemeColor(String hex) async {
    final s = state.school;
    if (s == null) return;
    final updated = s.copyWith(colorHex: hex);
    await _saveSchool(updated);
    state = state.copyWith(school: updated);
  }

  School _applyBranding(School base, Map<String, dynamic> d) => base.copyWith(
        name: d['name']?.toString(),
        logoUrl: d['logo_url']?.toString(),
        colorHex: d['theme_color']?.toString(),
        motto: d['motto']?.toString(),
        isTrial: d['is_trial'] == true,
        periodName: d['period_name']?.toString(),
      );

  // ---------- school ----------

  /// Finds a school from its code and loads its branding. Does not save anything.
  Future<School> lookupSchool(String input) async {
    final code = input.trim().toLowerCase();
    final d = await _api.request('GET', kGlobalBase, 'schools/lookup',
        query: {'code': code});
    final m = Map<String, dynamic>.from(d as Map);
    var school = School(
      name: (m['name'] ?? '').toString(),
      code: (m['code'] ?? code).toString(),
      apiBase: (m['api_base'] ?? '').toString(),
      logoUrl: m['logo_url']?.toString(),
      expired: m['status'] == 'expired',
    );
    if (school.apiBase.isEmpty) {
      throw ApiException(0, 'bad_response', 'The server sent an unexpected reply.');
    }
    try {
      final b = await _api.request('GET', school.apiBase, 'branding');
      if (b is Map) school = _applyBranding(school, Map<String, dynamic>.from(b));
    } catch (_) {
      // branding is a bonus: keep the lookup details
    }
    return school;
  }

  Future<void> selectSchool(School school) async {
    if (state.school?.code != school.code) await _clearSession();
    await _saveSchool(school);
    state = AppState(phase: Phase.needLogin, school: school);
  }

  Future<void> changeSchool() async {
    await _dropAllStash();
    await _removeDevice();
    try {
      await _api.request('POST', state.school?.apiBase ?? '', 'auth/logout',
          body: {}, token: _token);
    } catch (_) {}
    await _clearSession();
    await _prefs.remove(_kSchool);
    state = const AppState(phase: Phase.needSchool);
  }

  // ---------- sign in / out ----------

  Future<void> login(String loginId, String password) async {
    final school = state.school!;
    final d = await _api.request('POST', school.apiBase, 'auth/login', body: {
      'login_id': loginId.trim(),
      'password': password,
      'device_name': 'Recordly app',
      'device_id': _deviceId(),
    });
    final m = Map<String, dynamic>.from(d as Map);
    _token = m['token'].toString();
    try {
      await _secure.write(key: _kToken, value: _token);
    } catch (_) {}
    final raw = Map<String, dynamic>.from(m['profile'] as Map);
    await _saveProfile(raw);
    state = state.copyWith(
        phase: Phase.ready, profile: Profile(raw), clearNotice: true, clearLock: true);
    checkSubscription();
    _registerDevice();
    _refreshBranding();
  }

  /// Super Admin support access: signs in with a one-time support link instead of a username and password.
  Future<void> supportLogin(String link) async {
    final m = RegExp(r'https?://([a-z0-9-]+)\.recordly\.ng', caseSensitive: false).firstMatch(link);
    if (m != null && state.school?.code != m.group(1)!.toLowerCase()) {
      final school = await lookupSchool(m.group(1)!);
      await selectSchool(school);
    }
    final school = state.school!;
    final d = await _api.request('POST', school.apiBase, 'auth/support', body: {
      'link': link.trim(),
      'device_id': _deviceId(),
    });
    final r = Map<String, dynamic>.from(d as Map);
    _token = r['token'].toString();
    try {
      await _secure.write(key: _kToken, value: _token);
    } catch (_) {}
    final raw = Map<String, dynamic>.from(r['profile'] as Map);
    await _saveProfile(raw);
    state = state.copyWith(phase: Phase.ready, profile: Profile(raw), clearNotice: true, clearLock: true);
    checkSubscription();
    _refreshBranding();
  }

  // ---------- school switcher ----------
  // The schools an admin has linked (Settings > Switch school). When the admin leaves a school, that school's sign-in stays on the phone
  // (token in secure storage, profile and school details in preferences, all under the school code), so going back is instant and nothing
  // is lost. Saved offline data is already tagged with the school code, so one school's data never shows in another.
  // Signing out removes every kept session.
  static const _kStash = 'stash_codes_v1';

  List<String> get _stashCodes => List<String>.from(_prefs.getStringList(_kStash) ?? const <String>[]);

  /// Keeps the current school's sign-in so the admin can come back to it without a ticket.
  Future<void> _stashCurrent() async {
    final s = state.school;
    final t = _token;
    final p = _prefs.getString(_kProfile);
    if (s == null || t == null || p == null) return;
    try {
      await _secure.write(key: 'token_v1:${s.code}', value: t);
    } catch (_) {
      return;
    }
    await _prefs.setString('profile_v1:${s.code}', p);
    await _prefs.setString('school_v1:${s.code}', jsonEncode(s.toJson()));
    final codes = _stashCodes.where((c) => c != s.code).toList()..add(s.code);
    await _prefs.setStringList(_kStash, codes);
  }

  /// Forgets one kept session. With [revoke] the server is told to end it too (best effort).
  Future<void> _dropStash(String code, {bool revoke = false}) async {
    String? tok;
    try {
      tok = await _secure.read(key: 'token_v1:$code');
    } catch (_) {}
    if (revoke && tok != null) {
      try {
        final sj = _prefs.getString('school_v1:$code');
        if (sj != null) {
          final sc = School.fromJson(Map<String, dynamic>.from(jsonDecode(sj) as Map));
          await _api.request('POST', sc.apiBase, 'auth/logout', body: {}, token: tok);
        }
      } catch (_) {}
    }
    try {
      await _secure.delete(key: 'token_v1:$code');
    } catch (_) {}
    await _prefs.remove('profile_v1:$code');
    await _prefs.remove('school_v1:$code');
    await _prefs.setStringList(_kStash, _stashCodes.where((c) => c != code).toList());
  }

  Future<void> _dropAllStash() async {
    for (final c in _stashCodes) {
      await _dropStash(c, revoke: true);
    }
  }

  /// Forgets the kept sign-in of a school the admin took off the list.
  Future<void> forgetLinkedSession(String code) => _dropStash(code.trim().toLowerCase(), revoke: true);

  /// Opens another linked school as its admin. Uses the sign-in kept on this phone when there is one; otherwise asks the school we are in
  /// for a one-time ticket (POST schools/switch) and signs in with it (POST auth/switch). The school we leave stays signed in on the phone.
  Future<void> switchToSchool(String code) async {
    code = code.trim().toLowerCase();
    final oldSchool = state.school;
    if (oldSchool == null || oldSchool.code == code) return;

    School? school;
    String? token;
    Map<String, dynamic>? raw;

    // 1. a sign-in kept on this phone (checked with the server first)
    try {
      final kept = await _secure.read(key: 'token_v1:$code');
      final sj = _prefs.getString('school_v1:$code');
      if (kept != null && sj != null) {
        final sc = School.fromJson(Map<String, dynamic>.from(jsonDecode(sj) as Map));
        final me = await _api.request('GET', sc.apiBase, 'me', token: kept);
        school = sc;
        token = kept;
        raw = Map<String, dynamic>.from(me as Map);
      }
    } catch (_) {
      school = null;
      token = null;
      raw = null;
    }

    // 2. otherwise a one-time ticket from the school we are in
    if (token == null) {
      final d = Map<String, dynamic>.from(await authed('POST', 'schools/switch', body: {'code': code}) as Map);
      school = await lookupSchool('${d['code']}');
      final r = await _api.request('POST', school.apiBase, 'auth/switch', body: {
        'ticket': '${d['ticket']}',
        'device_name': 'Recordly app',
        'device_id': _deviceId(),
      });
      final m = Map<String, dynamic>.from(r as Map);
      token = m['token'].toString();
      raw = Map<String, dynamic>.from(m['profile'] as Map);
    }

    await _removeDevice(); // push notices of the school we are leaving stop on this phone
    await _stashCurrent(); // keep that school's sign-in for the way back
    await _dropStash(code); // the school we enter is now the current one
    _token = token;
    try {
      await _secure.write(key: _kToken, value: token);
    } catch (_) {}
    await _saveSchool(school!);
    await _saveProfile(raw!);
    state = AppState(phase: Phase.ready, school: school, profile: Profile(raw));
    checkSubscription();
    _registerDevice();
    _refreshBranding();
  }

  Future<void> _registerDevice() async {
    try {
      final t = _prefs.getString('fcm_token_v1');
      await authed('POST', 'devices', body: {
        'device_id': _deviceId(),
        'platform': 'android',
        if (t != null && t.isNotEmpty) 'fcm_token': t,
      });
    } catch (_) {}
  }

  /// Called by the push service when Firebase gives this phone a (new) token.
  Future<void> registerPushToken(String token) async {
    await _prefs.setString('fcm_token_v1', token);
    await _registerDevice();
  }

  /// Best effort: stop push notices to this phone for the current user.
  Future<void> _removeDevice() async {
    final school = state.school;
    if (school == null || _token == null) return;
    try {
      await _api.request('POST', school.apiBase, 'devices/remove',
          body: {'device_id': _deviceId()}, token: _token);
    } catch (_) {}
  }

  Future<void> logout({bool all = false}) async {
    final school = state.school;
    await _dropAllStash(); // the other linked schools are signed out of this phone too
    await _removeDevice();
    if (school != null && _token != null) {
      try {
        await _api.request('POST', school.apiBase, 'auth/logout',
            body: all ? {'all': true} : {}, token: _token);
      } catch (_) {}
    }
    await _clearSession();
    await clearDownloads();
    state = AppState(phase: Phase.needLogin, school: school);
  }

  /// Asks the server whether the school is active and shows or clears the locked screen.
  /// Quietly does nothing when there is no connection.
  Future<void> checkSubscription() async {
    try {
      final d = await authed('GET', 'subscription/status');
      final m = Map<String, dynamic>.from(d as Map);
      final planNow = '${m['plan'] ?? ''}'.toLowerCase();
      if (planNow != state.plan) state = state.copyWith(plan: planNow);
      if (m['expired'] == true) {
        state = state.copyWith(lock: m);
      } else if (state.lock != null) {
        state = state.copyWith(clearLock: true);
      }
    } on ApiException catch (e) {
      _lockFrom(e);
    } catch (_) {}
  }

  void _lockFrom(ApiException e) {
    if (e.code != 'subscription_expired') return;
    final sub = e.extra['subscription'];
    state = state.copyWith(lock: sub is Map ? Map<String, dynamic>.from(sub) : {'expired': true, 'audience': 'staff'});
  }

  Future<void> refreshProfile({bool throwOnError = false}) async {
    try {
      final d = await authed('GET', 'me');
      final raw = Map<String, dynamic>.from(d as Map);
      await _saveProfile(raw);
      state = state.copyWith(profile: Profile(raw));
      checkSubscription();
    } on ApiException catch (e) {
      if (e.isUnauthenticated) return; // authed() already moved to the sign-in screen
      if (throwOnError) rethrow;
    }
  }

  /// A request that carries the token. A rejected token sends the user to sign in.
  Future<dynamic> authed(String method, String path,
      {Map<String, dynamic>? query, Map<String, dynamic>? body}) async {
    final school = state.school;
    if (school == null || _token == null) {
      throw ApiException(401, 'unauthenticated', 'Please sign in.');
    }
    try {
      return await _api.request(method, school.apiBase, path,
          query: query, body: body, token: _token);
    } on ApiException catch (e) {
      if (e.isUnauthenticated) {
        await _clearSession();
        state = AppState(
          phase: Phase.needLogin,
          school: school,
          notice: 'Your session has ended. Please sign in again.',
        );
      }
      _lockFrom(e);
      rethrow;
    }
  }

  /// Like [authed] but sends a file (multipart). A rejected token sends the user to sign in.
  Future<dynamic> authedUpload(String path,
      {required String fileField,
      required List<int> bytes,
      required String filename,
      Map<String, String> fields = const {}}) async {
    final school = state.school;
    if (school == null || _token == null) {
      throw ApiException(401, 'unauthenticated', 'Please sign in.');
    }
    try {
      return await _api.upload(school.apiBase, path,
          fileField: fileField,
          bytes: bytes,
          filename: filename,
          fields: fields,
          token: _token);
    } on ApiException catch (e) {
      if (e.isUnauthenticated) {
        await _clearSession();
        state = AppState(
          phase: Phase.needLogin,
          school: school,
          notice: 'Your session has ended. Please sign in again.',
        );
      }
      rethrow;
    }
  }

  /// A GET that keeps a saved copy. With no connection it returns the saved copy and marks the screen as offline.
  Future<dynamic> cachedGet(String path, {Map<String, dynamic>? query}) async {
    final key = OfflineStore.cacheKey(state, path, query);
    try {
      final d = await authed('GET', path, query: query);
      await OfflineStore.putCache(_prefs, key, d);
      ref.read(staleProvider.notifier).state = null;
      return d;
    } on ApiException catch (e) {
      if (!e.isNetwork) rethrow;
      final hit = OfflineStore.getCache(_prefs, key);
      if (hit == null) {
        throw ApiException(0, 'network',
            'No connection, and this has not been opened on this phone before. Connect to the internet and try again.');
      }
      ref.read(staleProvider.notifier).state = hit.time;
      return hit.data;
    }
  }

  /// Sends a save. With no connection the change is kept on the phone and uploaded later; returns true when queued.
  /// A rejection from the server (for example a closed day) is thrown, not queued.
  Future<bool> sendQueued(String path,
      {required Map<String, dynamic> body, required String label, required String dedupeKey}) async {
    try {
      await authed('POST', path, body: body);
      return false;
    } on ApiException catch (e) {
      if (!e.isNetwork) rethrow;
      await OfflineStore.enqueue(_prefs, state,
          {'key': dedupeKey, 'method': 'POST', 'path': path, 'body': body, 'label': label});
      ref.invalidate(syncProvider);
      return true;
    }
  }

  @visibleForTesting
  String? get debugToken => _token;
}
