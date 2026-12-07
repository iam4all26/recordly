import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

class StaffAttendanceScreen extends ConsumerStatefulWidget {
  const StaffAttendanceScreen({super.key});

  @override
  ConsumerState<StaffAttendanceScreen> createState() => _StaffAttendanceScreenState();
}

class _StaffAttendanceScreenState extends ConsumerState<StaffAttendanceScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _result;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'staff-attendance/today') as Map);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<Position> _position() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw 'Turn on your phone location (GPS) and try again.';
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      throw 'Location permission is needed to sign in. Allow it in your phone settings.';
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
    );
  }

  Future<void> _sign(String action) async {
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final needsGps = (_d?['geofence'] ?? 'none') != 'none';
      final body = <String, dynamic>{'action': action};
      if (needsGps) {
        final p = await _position();
        body['latitude'] = p.latitude;
        body['longitude'] = p.longitude;
        body['accuracy'] = p.accuracy;
        body['mocked'] = p.isMocked;
      }
      final r = Map<String, dynamic>.from(
          await _ctrl.authed('POST', 'staff-attendance/sign', body: body) as Map);
      _result = (r['message'] ?? 'Done').toString();
      await _load(quiet: true);
    } on ApiException catch (e) {
      _error = e.message;
    } on String catch (m) {
      _error = m;
    } catch (_) {
      _error = 'Could not get your location. Move to an open area and try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

    Widget _time(String label, dynamic value, IconData icon, Color color) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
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
    final d = _d;
    final state = (d?['state'] ?? '').toString();
    Widget body;
    if (_loading && d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = ListView(padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        if (_result != null)
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(12)),
            child: Text(_result!, style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.w600)),
          ),
        if (d != null) ...[
          Text('Today, ${d['date']}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: _time('Signed in', d['sign_in_time'], Icons.login, accentAt(1))),
                  const SizedBox(width: 10),
                  Expanded(child: _time('Signed out', d['sign_out_time'], Icons.logout, accentAt(2))),
                ]),
                if (d['geofence'] == 'single') ...[
                  const SizedBox(height: 6),
                  Text('You must be within ${(d['radius_m'] as num).round()} m of the school.'),
                ],
                if (d['geofence'] == 'multi') ...[
                  const SizedBox(height: 6),
                  const Text('You must be at one of the school campuses.'),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 16),
          if (state == 'holiday')
            Text('Today is a holiday (${d['holiday']}). Attendance not required.')
          else if (state == 'completed')
            const Text('You have completed your attendance for today.')
          else
            SizedBox(
              height: 56,
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _sign(state == 'signed_in' ? 'sign_out' : 'sign_in'),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(state == 'signed_in' ? Icons.logout : Icons.login),
                label: Text(state == 'signed_in' ? 'Sign out' : 'Sign in'),
              ),
            ),
        ],
      ]);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Staff sign in')),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}
