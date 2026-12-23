import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:trusted_time/trusted_time.dart';
import '../core/api.dart';
import '../core/background_sync.dart';
import '../core/offline.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

/// Staff sign in and sign out that works with no connection.
///
/// The school's coordinates, radius, holidays and the server clock are downloaded once and kept on the phone.
/// After that the phone only reads its own GPS, checks the distance itself, and records the sign in or sign out.
/// The record waits in the app's upload queue and is sent in the background as soon as the phone is online;
/// the server checks the position again and keeps the time the staff member actually signed.
class StaffAttendanceScreen extends ConsumerStatefulWidget {
  const StaffAttendanceScreen({super.key});

  @override
  ConsumerState<StaffAttendanceScreen> createState() => _StaffAttendanceScreenState();
}

class _StaffAttendanceScreenState extends ConsumerState<StaffAttendanceScreen> {
  Map<String, dynamic>? _cfg; // saved copy of GET staff-attendance/config
  Map<String, dynamic> _day = {}; // today's record on this phone: {date, sign_in, sign_out}
  bool _busy = false;
  bool _refreshing = false;
  String? _error;
  String? _result;

  late final String _scope;

  @override
  void initState() {
    super.initState();
    _scope = OfflineStore.scopeOf(ref.read(appProvider));
    final p = ref.read(prefsProvider);
    _cfg = _readMap(p.getString('sa_cfg_v1|$_scope'));
    _day = _readMap(p.getString('sa_day_v1|$_scope')) ?? {};
    _refresh();
    _checkClock();
    _startLive();
  }

  @override
  void dispose() {
    _live_sub?.cancel();
    super.dispose();
  }

  Position? _live; // latest reading while the screen is open (also makes sign in faster)
  StreamSubscription<Position>? _live_sub;
  String? _liveProblem;

  /// Reads the phone position while this screen is open, so the staff member can see where the phone thinks it is
  /// and the sign in button already has a warm GPS fix. It stops when the screen closes.
  Future<void> _startLive() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) setState(() => _liveProblem = 'Phone location (GPS) is off.');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) setState(() => _liveProblem = 'Location permission is not allowed.');
        return;
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && _live == null && mounted) setState(() => _live = last);
      final LocationSettings settings = defaultTargetPlatform == TargetPlatform.android
          ? AndroidSettings(accuracy: LocationAccuracy.high, distanceFilter: 0, intervalDuration: const Duration(seconds: 2))
          : const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 0);
      _live_sub = Geolocator.getPositionStream(locationSettings: settings).listen((p) {
        // a coarse tower/Wi-Fi reading (large accuracy) must not replace a better recent one
        final old = _live;
        if (old != null && p.accuracy > old.accuracy && DateTime.now().difference(old.timestamp).inSeconds.abs() < 30) return;
        if (mounted) setState(() {
          _live = p;
          _liveProblem = null;
        });
      }, onError: (_) {});
    } catch (_) {}
  }

  /// Shows the phone coordinates next to the school coordinates, the distance and whether the phone is inside.
  Widget _placeCard() {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final fences = _fences();
    final names = <String>[];
    final raw = _cfg?['campuses'];
    if (raw is List) {
      for (final c in raw.whereType<Map>()) {
        names.add((c['name'] ?? 'School').toString());
      }
    }
    final p = _live;
    String coord(double a, double b) => '${a.toStringAsFixed(6)}, ${b.toStringAsFixed(6)}';
    String? verdict;
    Color vc = cs.outline;
    double? nearest;
    if (p != null) {
      final acc = p.accuracy.clamp(0, 100).toDouble();
      var inside = false;
      for (final f in fences) {
        final d = _metres(f[0], f[1], p.latitude, p.longitude);
        if (nearest == null || d < nearest) nearest = d;
        if (d <= f[2] + 15 + acc) inside = true;
      }
      var withinRadius = false;
      for (final f in fences) {
        if (_metres(f[0], f[1], p.latitude, p.longitude) <= f[2]) withinRadius = true;
      }
      verdict = withinRadius
          ? 'Inside the school area'
          : inside
              ? 'Probably inside (GPS accuracy is low)'
              : 'Outside the school area';
      vc = withinRadius ? Colors.green : inside ? Colors.orange : cs.error;
    }
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.my_location, size: 18),
          const SizedBox(width: 8),
          Text('Location check', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        Text('Your phone', style: t.labelMedium),
        if (p != null) ...[
          SelectableText(coord(p.latitude, p.longitude), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
          Text('GPS accuracy about ${p.accuracy.round()} m', style: t.bodySmall),
        ] else
          Text(_liveProblem ?? 'Finding your location...', style: t.bodySmall),
        const SizedBox(height: 8),
        for (var i = 0; i < fences.length; i++) ...[
          Text(names.length > i ? names[i] : 'School', style: t.labelMedium),
          SelectableText(coord(fences[i][0], fences[i][1]), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
          Text('Allowed distance ${fences[i][2].round()} m'
              '${p != null ? ' | you are ${_metres(fences[i][0], fences[i][1], p.latitude, p.longitude).round()} m away' : ''}',
              style: t.bodySmall),
          const SizedBox(height: 6),
        ],
        if (verdict != null)
          Text(verdict, style: t.bodyMedium?.copyWith(color: vc, fontWeight: FontWeight.w800)),
      ]),
    );
  }

  bool _checkingClock = false;

  /// Asks the trusted clock for a fresh time sync (when online) and updates the status line.
  Future<void> _checkClock() async {
    if (_checkingClock) return;
    setState(() => _checkingClock = true);
    await ensureTrustedClock();
    if (mounted) setState(() => _checkingClock = false);
  }

  Map<String, dynamic>? _readMap(String? s) {
    if (s == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(s) as Map);
    } catch (_) {
      return null;
    }
  }

  AppController get _ctrl => ref.read(appProvider.notifier);

  // ---- school clock: server time plus the offset measured when the settings were last downloaded ----
  int get _offsetMs => (_cfg?['offset_ms'] as num?)?.toInt() ?? 0;
  int get _tz => (_cfg?['tz_offset'] as num?)?.toInt() ?? 3600;
  /// The tamper-checked clock when it is available; otherwise the phone clock corrected by the server time measured
  /// at the last download. Changing the phone's clock does not move the tamper-checked clock.
  int? _freshOffsetAt; // phone time (ms) when the server time was last downloaded successfully

  int? get _trustedMs {
    try {
      if (TrustedTime.isTrusted) {
        final t = TrustedTime.now().millisecondsSinceEpoch;
        final dev = DateTime.now().millisecondsSinceEpoch;
        // The tamper-checked clock can fall behind after the phone sleeps for hours. When it disagrees with the
        // phone by more than 5 minutes, use the server time downloaded in the last 15 minutes instead; with no
        // recent server time, fall back to the phone clock, which the server then marks for review.
        if ((t - dev).abs() > 5 * 60 * 1000) {
          final f = _freshOffsetAt;
          if (f != null && dev - f < 15 * 60 * 1000) return dev + _offsetMs;
          return null;
        }
        return t;
      }
    } catch (_) {}
    return null;
  }

  bool get _clockTrusted => _trustedMs != null;
  int get _nowEpochMs => _trustedMs ?? (DateTime.now().millisecondsSinceEpoch + _offsetMs);
  DateTime get _schoolNow => DateTime.fromMillisecondsSinceEpoch(_nowEpochMs + _tz * 1000, isUtc: true);

  String _date(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  String _clock(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '${h.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} ${t.hour >= 12 ? 'PM' : 'AM'}';
  }

  int _waiting() => OfflineStore.loadList(ref.read(prefsProvider), OfflineStore.queueKey(ref.read(appProvider)))
      .where((e) => (e['key'] ?? '').toString().startsWith('sa|'))
      .length;

  Future<void> _saveDay() => ref.read(prefsProvider).setString('sa_day_v1|$_scope', jsonEncode(_day));

  /// Downloads the settings quietly. Never blocks the screen; with no connection the saved copy is used.
  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'staff-attendance/config') as Map);
      d['offset_ms'] = ((d['server_epoch'] as num).toInt() * 1000) - DateTime.now().millisecondsSinceEpoch;
      _freshOffsetAt = DateTime.now().millisecondsSinceEpoch;
      _cfg = d;
      await ref.read(prefsProvider).setString('sa_cfg_v1|$_scope', jsonEncode(d));
      // the server's view of today replaces ours only when nothing is waiting to upload
      if (_waiting() == 0) {
        _day = {'date': d['date'], 'sign_in': d['sign_in_time'], 'sign_out': d['sign_out_time']};
        await _saveDay();
      }
      _error = null;
    } on ApiException catch (e) {
      if (!e.isNetwork && _cfg == null) _error = e.message;
    } catch (_) {}
    if (mounted) setState(() => _refreshing = false);
  }

  String? _status; // live message while the phone is finding its position

  bool _posStale = false; // true when the position used is an old saved one, not a fresh reading

  /// Finds the phone position quickly. It never waits more than about 10 seconds and it does not throw when no
  /// reading arrives: it returns null and the sign in is saved for the admin to review instead of failing.
  /// 1. any saved position is used as a first candidate straight away;
  /// 2. a quick low-power (network / Wi-Fi) fix and a normal GPS stream run together;
  /// 3. it stops as soon as a reading puts the phone inside the school by the same rule the server uses, so a
  ///    phone indoors with a 40 m accuracy signs in in a second or two instead of waiting for a perfect GPS fix.
  Future<Position?> _position() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw 'Turn on your phone location (GPS) and try again.';
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      throw 'Location permission is needed to sign in. Allow it in your phone settings.';
    }
    _posStale = false;
    Position? best;
    Position? saved;
    try {
      saved = await Geolocator.getLastKnownPosition();
    } catch (_) {}
    final done = Completer<void>();
    String? fake;
    void consider(Position p) {
      if (p.isMocked) {
        fake = 'A fake location was detected. Turn off mock locations and try again.';
        if (!done.isCompleted) done.complete();
        return;
      }
      if (best == null || p.accuracy < best!.accuracy) best = p;
      if (mounted) setState(() => _status = 'Finding your location... accuracy ${best!.accuracy.round()} m');
      if (_acceptable(best!)) {
        if (!done.isCompleted) done.complete();
      }
    }

    // a fresh saved position (under 2 minutes) can already be enough
    if (saved != null && DateTime.now().difference(saved.timestamp).inSeconds.abs() < 120) consider(saved);
    final warm = _live;
    if (warm != null && DateTime.now().difference(warm.timestamp).inSeconds.abs() < 20) consider(warm);

    StreamSubscription<Position>? sub;
    if (!done.isCompleted) {
      final LocationSettings settings = defaultTargetPlatform == TargetPlatform.android
          ? AndroidSettings(accuracy: LocationAccuracy.high, distanceFilter: 0, intervalDuration: const Duration(seconds: 1))
          : const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 0);
      sub = Geolocator.getPositionStream(locationSettings: settings).listen(consider, onError: (_) {});
      // a quick low-power fix in parallel (network / Wi-Fi), usually back within a second or two
      Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 6)))
          .then(consider)
          .catchError((_) {});
      try {
        await done.future.timeout(const Duration(seconds: 10));
      } on TimeoutException {
        // use the best reading collected so far
      }
      await sub.cancel();
    }
    if (mounted) setState(() => _status = null);
    if (fake != null) throw fake!;
    if (best == null && saved != null) {
      // nothing fresh arrived: an older saved position is better than failing
      best = saved;
      _posStale = true;
    }
    return best;
  }

  /// A reading that is good enough to stop waiting: accurate to 25 m, or (with an accuracy of 80 m or better)
  /// inside the school by the server rule, which already allows for the accuracy.
  bool _acceptable(Position p) {
    if (p.accuracy <= 25) return true;
    if (_clearlyInside(p)) return true;
    if (p.accuracy > 80) return false;
    final acc = p.accuracy.clamp(0, 100).toDouble();
    for (final f in _fences()) {
      if (_metres(f[0], f[1], p.latitude, p.longitude) <= f[2] + 15 + acc) return true;
    }
    return false;
  }

  /// The campuses saved on the phone as [lat, lng, radius] lists.
  List<List<double>> _fences() {
    final raw = _cfg?['campuses'];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((c) => [(c['lat'] as num).toDouble(), (c['lng'] as num).toDouble(), (c['radius'] as num).toDouble()])
        .toList();
  }

  /// True when the whole accuracy circle of the reading is inside a campus (no need to wait for a better reading).
  bool _clearlyInside(Position p) {
    if ((_cfg?['geofence'] ?? 'none') == 'none') return false;
    for (final f in _fences()) {
      if (_metres(f[0], f[1], p.latitude, p.longitude) + p.accuracy <= f[2]) return true;
    }
    return false;
  }

  double _metres(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  /// Same rule as the server: the allowed radius plus 15 m plus the GPS accuracy (at most 100 m).
  /// Returns null when inside. When outside it returns a short text for the admin, unless the phone is clearly far
  /// away (more than 100 m beyond the allowed distance even after the accuracy), which is refused with a message.
  String? _checkPlace(Position p) {
    final kind = (_cfg?['geofence'] ?? 'none').toString();
    if (kind == 'none') return null;
    final fences = _fences();
    if (fences.isEmpty) return null;
    final acc = p.accuracy.clamp(0, 100).toDouble();
    double nearest = double.infinity;
    double allowed = 0;
    for (final f in fences) {
      final d = _metres(f[0], f[1], p.latitude, p.longitude);
      if (d <= f[2] + 15 + acc) return null;
      if (d < nearest) {
        nearest = d;
        allowed = f[2];
      }
    }
    // a reading with accuracy worse than 100 m is too rough to refuse anyone on; it is saved for review instead
    final flagOnly = (_cfg?['enforce'] ?? 'block') == 'flag'; // the admin chose to mark outside sign ins for review, not refuse them
    if (!flagOnly && p.accuracy <= 100 && nearest - acc > allowed + 15 + 100) {
      throw 'You are about ${nearest.round()} m from the school (allowed: ${allowed.round()} m). Move closer and try again.';
    }
    return 'Outside by GPS: ${nearest.round()} m from school, allowed ${allowed.round()} m, GPS accuracy ${p.accuracy.round()} m';
  }

  /// The holiday name for a date, or null. PHP sends an empty list ([]) instead of an empty object when there are no
  /// holidays, so anything that is not a map simply means "no holidays".
  String? _holidayOn(Map<String, dynamic>? cfg, String day) {
    final h = cfg?['holidays'];
    if (h is Map && h[day] != null) return h[day].toString();
    return null;
  }

  String _state() {
    final today = _date(_schoolNow);
    if (_holidayOn(_cfg, today) != null) return 'holiday';
    final d = _day['date'] == today ? _day : const <String, dynamic>{};
    if (d['sign_in'] != null && d['sign_out'] != null) return 'completed';
    if (d['sign_in'] != null) return 'signed_in';
    return 'can_sign_in';
  }

  Future<void> _sign(String action) async {
    final cfg = _cfg;
    if (cfg == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final kind = (cfg['geofence'] ?? 'none').toString();
      final body = <String, dynamic>{'action': action};
      String? phoneNote;
      if (kind != 'none' && action == 'sign_in') {
        // only signing in needs the phone position; signing out works from anywhere
        final p = await _position();
        if (p == null) {
          // no reading at all: save the sign in anyway and let the admin review it
          phoneNote = 'No GPS position could be read on the phone';
          body['phone_check'] = 'no_gps';
          body['mocked'] = false;
        } else {
          if (p.isMocked) throw 'A fake location was detected. Turn off mock locations and try again.';
          if (_posStale) {
            phoneNote = 'Only an older saved position was available';
            try {
              final n = _checkPlace(p);
              if (n != null) phoneNote = '$phoneNote. $n';
            } catch (_) {}
          } else {
            phoneNote = _checkPlace(p);
          }
          body['phone_check'] = phoneNote ?? 'inside';
          body['latitude'] = p.latitude;
          body['longitude'] = p.longitude;
          body['accuracy'] = p.accuracy;
          body['mocked'] = false;
        }
      }
      if (!_clockTrusted) await ensureTrustedClock(); // one quick attempt so a fresh install can still be verified
      final epoch = _nowEpochMs ~/ 1000;
      final cid = 'sa-$_scope-$epoch-$action'.replaceAll(RegExp(r'[^A-Za-z0-9_.:-]'), '');
      body['client_id'] = cid;
      body['at'] = epoch;
      body['time_source'] = _clockTrusted ? 'trusted' : 'device';
      body['anchor_epoch'] = (cfg['server_epoch'] as num?)?.toInt() ?? 0; // the phone's last contact with the server
      final label = _clock(_schoolNow);
      final today = _date(_schoolNow);
      if (_day['date'] != today) _day = {'date': today, 'sign_in': null, 'sign_out': null};
      _day[action == 'sign_in' ? 'sign_in' : 'sign_out'] = label;
      await _saveDay();
      await OfflineStore.enqueue(ref.read(prefsProvider), ref.read(appProvider), {
        'key': 'sa|$cid',
        'method': 'POST',
        'path': 'staff-attendance/sync',
        'body': body,
        'label': 'Staff ${action == 'sign_in' ? 'sign in' : 'sign out'} at $label',
      });
      _result = (action == 'sign_in'
              ? 'You have signed in at $label.'
              : 'You have signed out at $label. Have a great day!') +
          (phoneNote != null ? ' Your phone could not confirm your exact position, so the record is marked for the admin to review.' : '') +
          (_clockTrusted ? '' : ' Your phone clock could not be verified, so this record is marked for the admin to review.');
      // upload in the background; with no connection the record simply waits
      ref.read(syncProvider.notifier).flush().then((_) {
        if (mounted) {
          setState(() {});
          if (_waiting() == 0) _refresh();
        }
      });
    } on String catch (m) {
      _error = m;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not get your location. Move to an open area and try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _time(String label, dynamic value, IconData icon, Color color) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.labelMedium),
            Text('${value ?? '-'}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sync = ref.watch(syncProvider); // rebuilds when an upload finishes
    final cfg = _cfg;
    final waiting = _waiting();
    final refused = sync.failed.where((f) => (f['label'] ?? '').toString().startsWith('Staff ')).toList();
    Widget body;
    if (cfg == null) {
      body = ListView(padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        if (_refreshing)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
        else ...[
          const Text('Connect to the internet once so the phone can download the school location. After that, sign in and sign out work with no connection.'),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _refresh, icon: const Icon(Icons.download), label: const Text('Download school location')),
        ],
      ]);
    } else {
      final state = _state();
      final today = _date(_schoolNow);
      final day = _day['date'] == today ? _day : const <String, dynamic>{};
      final holiday = _holidayOn(cfg, today);
      final campusList = cfg['campuses'];
      final firstCampus = campusList is List && campusList.isNotEmpty && campusList.first is Map ? campusList.first as Map : null;
      final radius = firstCampus?['radius'];
      body = ListView(padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        for (final f in refused)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(child: Text('${f['label']}: ${f['message']}', style: TextStyle(color: cs.onErrorContainer))),
              IconButton(
                tooltip: 'Dismiss',
                icon: Icon(Icons.close, color: cs.onErrorContainer),
                onPressed: () => ref.read(syncProvider.notifier).dismissFailed(sync.failed.indexOf(f)),
              ),
            ]),
          ),
        if (_result != null)
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(12)),
            child: Text(_result!, style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.w600)),
          ),
        if (waiting > 0)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: cs.tertiaryContainer, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(Icons.cloud_upload_outlined, color: cs.onTertiaryContainer),
              const SizedBox(width: 10),
              Expanded(child: Text('$waiting record${waiting == 1 ? '' : 's'} saved on this phone. They upload automatically when you are online.', style: TextStyle(color: cs.onTertiaryContainer))),
            ]),
          ),
        Text('Today, $today', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        RkCard(
          margin: EdgeInsets.zero,
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: _time('Signed in', day['sign_in'], Icons.login, accentAt(1))),
                const SizedBox(width: 10),
                Expanded(child: _time('Signed out', day['sign_out'], Icons.logout, accentAt(2))),
              ]),
              if (cfg['geofence'] == 'single' && radius is num) ...[
                const SizedBox(height: 6),
                Text('You must be within ${radius.round()} m of the school to sign in. Signing out works from anywhere.'),
              ],
              if (cfg['geofence'] == 'multi') ...[
                const SizedBox(height: 6),
                const Text('You must be at one of the school campuses.'),
              ],
              const SizedBox(height: 6),
              Text('Works without internet. The school location is saved on this phone.', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: Text('Phone clock check: ${_checkingClock ? 'checking...' : clockStatus}', style: Theme.of(context).textTheme.bodySmall)),
                TextButton(onPressed: _checkingClock ? null : _checkClock, child: const Text('Check again')),
              ]),
            ]),
          ),
        ),
        if ((cfg['geofence'] ?? 'none') != 'none' && _fences().isNotEmpty && state != 'signed_in' && state != 'completed') _placeCard(),
        const SizedBox(height: 16),
        if (state == 'holiday')
          Text('Today is a holiday (${holiday ?? ''}). Attendance not required.')
        else if (state == 'completed')
          const Text('You have completed your attendance for today.')
        else
          SizedBox(
            height: 56,
            child: FilledButton.icon(
              style: state == 'signed_in' ? FilledButton.styleFrom(backgroundColor: const Color(0xFFC62828), foregroundColor: Colors.white) : null,
              onPressed: _busy ? null : () => _sign(state == 'signed_in' ? 'sign_out' : 'sign_in'),
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(state == 'signed_in' ? Icons.logout : Icons.login),
              label: Text(_busy && _status != null ? _status! : (state == 'signed_in' ? 'Sign out' : 'Sign in')),
            ),
          ),
      ]);
    }
    return Scaffold(
      body: Column(children: [
        RkHeader('Staff sign in', subtitle: 'Mark your attendance for today', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.how_to_reg_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
        Expanded(child: RefreshIndicator(onRefresh: _refresh, child: body)),
      ]),
    );
  }
}
