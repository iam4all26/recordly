import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../core/api.dart';
import '../core/pdf_export.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Places where staff can sign in. Used when the attendance mode (General settings) is multi-location. Admin only.
class SettingsLocationsScreen extends ConsumerStatefulWidget {
  const SettingsLocationsScreen({super.key});

  @override
  ConsumerState<SettingsLocationsScreen> createState() => _SettingsLocationsScreenState();
}

class _SettingsLocationsScreenState extends ConsumerState<SettingsLocationsScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _locations = [];
  String _mode = 'standard';
  bool _locAvailable = true;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'attendance/locations') as Map);
      _mode = (d['attendance_mode'] ?? 'standard').toString();
      _locAvailable = d['available'] != false;
      _locations = _maps(d['locations']);
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _post(Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'attendance/locations', body: body) as Map);
      _snack((d['message'] ?? 'Saved.').toString());
      final r = Map<String, dynamic>.from(await _ctrl.authed('GET', 'attendance/locations') as Map);
      _mode = (r['attendance_mode'] ?? 'standard').toString();
      _locations = _maps(r['locations']);
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _locationForm() async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _LocationForm(),
    );
    if (r == null) return;
    await _post({'action': 'add', ...r});
  }

  Future<void> _deleteLocation(Map<String, dynamic> l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete location?'),
        content: Text('${l['name']} will be deleted. This works only if no attendance was recorded there. Otherwise disable it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await _post({'action': 'delete', 'id': l['id']});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Attendance locations')),
      floatingActionButton: (_loading || _error != null)
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _locationForm,
              icon: const Icon(Icons.add),
              label: const Text('Add location'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    ErrorBox(_error!),
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: _load, child: const Text('Try again')),
                  ]),
                )
              : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
                  if (_mode != 'multi_location')
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: ErrorBox('Multi-location mode is off. These places are used only when the attendance mode in General settings is set to multi-location.'),
                    ),
                  if (!_locAvailable)
                    const ErrorBox('Locations are not available for this school yet.')
                  else if (_locations.isEmpty)
                    const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No locations yet. Add the school gate or campus.')))
                  else
                    for (final l in _locations)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            leading: AccentIcon(Icons.place, color: l['active'] == true ? Colors.green.shade600 : Colors.grey),
                            title: Text(l['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${(l['latitude'] as num).toStringAsFixed(5)}, ${(l['longitude'] as num).toStringAsFixed(5)}\nWithin ${l['radius']} m'),
                            isThreeLine: true,
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              PdfButton(path: 'attendance/locations/pdf', query: () => {'id': l['id']}, dialogTitle: 'Save QR sheet'),
                              Switch(
                                value: l['active'] == true,
                                onChanged: _busy ? null : (v) => _post({'action': 'toggle', 'id': l['id'], 'active': v}),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: _busy ? null : () => _deleteLocation(l),
                              ),
                            ]),
                          ),
                        ),
                      ),
                ]),
    );
  }
}

class _LocationForm extends StatefulWidget {
  const _LocationForm();

  @override
  State<_LocationForm> createState() => _LocationFormState();
}

class _LocationFormState extends State<_LocationForm> {
  final _name = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _radius = TextEditingController(text: '100');
  bool _locating = false;
  String? _problem;
  String? _note;

  @override
  void dispose() {
    _name.dispose();
    _lat.dispose();
    _lng.dispose();
    _radius.dispose();
    super.dispose();
  }

  Future<void> _useMyPosition() async {
    setState(() {
      _locating = true;
      _problem = null;
      _note = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw 'Turn on location (GPS) on this phone and try again.';
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        throw 'Location permission is needed. Allow it for Recordly in the phone settings.';
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25)),
      );
      if (p.isMocked) throw 'A fake location app is active. Turn it off and try again.';
      _lat.text = p.latitude.toStringAsFixed(6);
      _lng.text = p.longitude.toStringAsFixed(6);
      _note = 'Position filled in (accuracy about ${p.accuracy.round()} m). Stand at the place you want to mark.';
    } catch (e) {
      _problem = e is String ? e : 'Could not get your position. Move outside and try again.';
    }
    if (mounted) setState(() => _locating = false);
  }

  void _save() {
    final n = _name.text.trim();
    final lat = double.tryParse(_lat.text.trim());
    final lng = double.tryParse(_lng.text.trim());
    final r = int.tryParse(_radius.text.trim());
    if (n.isEmpty) return setState(() => _problem = 'Enter the location name.');
    if (lat == null || lng == null || lat < -90 || lat > 90 || lng < -180 || lng > 180 || (lat == 0 && lng == 0)) {
      return setState(() => _problem = 'Enter valid coordinates, or tap "Use my current position".');
    }
    if (r == null || r < 10 || r > 5000) return setState(() => _problem = 'The allowed radius must be from 10 to 5000 metres.');
    Navigator.pop(context, {'name': n, 'latitude': lat, 'longitude': lng, 'radius': r});
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('Add location', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: _name, maxLength: 100, decoration: const InputDecoration(labelText: 'Location name')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _locating ? null : _useMyPosition,
            icon: _locating
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.my_location),
            label: const Text('Use my current position'),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _lat,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))],
                decoration: const InputDecoration(labelText: 'Latitude'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _lng,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))],
                decoration: const InputDecoration(labelText: 'Longitude'),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _radius,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            decoration: const InputDecoration(labelText: 'Allowed distance (metres)', helperText: 'Staff must be within this distance to sign in.'),
          ),
          if (_note != null) ...[const SizedBox(height: 8), Text(_note!, style: Theme.of(context).textTheme.bodySmall)],
          if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Add location')),
        ]),
      ),
    );
  }
}
