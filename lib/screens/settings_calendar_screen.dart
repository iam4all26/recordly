import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _parse(String? s) {
  if (s == null || s.isEmpty) return null;
  final d = DateTime.tryParse(s);
  return (d == null || d.year < 2000) ? null : d;
}

String _nice(String? s) {
  final d = _parse(s);
  return d == null ? 'Not set' : '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// School holidays and staff sign-in locations. Admin only.
class SettingsCalendarScreen extends ConsumerStatefulWidget {
  const SettingsCalendarScreen({super.key});

  @override
  ConsumerState<SettingsCalendarScreen> createState() => _SettingsCalendarScreenState();
}

class _SettingsCalendarScreenState extends ConsumerState<SettingsCalendarScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  List<Map<String, dynamic>> _sessions = [], _terms = [], _holidays = [], _locations = [];
  int? _sessionId, _termId;
  bool _termDatesSet = true;
  String _mode = 'standard';
  bool _locAvailable = true;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  List<Map<String, dynamic>> get _termsOfSession => _terms.where((t) => t['session_id'] == _sessionId).toList();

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
      await _loadHolidays();
      await _loadLocations();
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadHolidays() async {
    final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'academics/holidays',
        query: {if (_sessionId != null) 'session_id': _sessionId, if (_termId != null) 'term_id': _termId}) as Map);
    _sessions = _maps(d['sessions']);
    _terms = _maps(d['terms']);
    _sessionId = (d['session_id'] as num?)?.toInt();
    _termId = (d['term_id'] as num?)?.toInt();
    _termDatesSet = d['term_dates_set'] == true;
    _holidays = _maps(d['holidays']);
  }

  Future<void> _loadLocations() async {
    final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'attendance/locations') as Map);
    _mode = (d['attendance_mode'] ?? 'standard').toString();
    _locAvailable = d['available'] != false;
    _locations = _maps(d['locations']);
  }

  Future<void> _reloadHolidays() async {
    setState(() => _busy = true);
    try {
      await _loadHolidays();
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Sends a change, shows the server's message and reloads both lists.
  Future<void> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      _snack((d['message'] ?? 'Saved.').toString());
      await _loadHolidays();
      await _loadLocations();
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _holidayForm([Map<String, dynamic>? h]) async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HolidayForm(holiday: h),
    );
    if (r == null) return;
    await _post('academics/holidays', {
      'action': h == null ? 'add' : 'edit',
      if (h != null) 'ids': h['ids'],
      ...r,
    });
  }

  Future<void> _deleteHoliday(Map<String, dynamic> h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete holiday?'),
        content: Text('${h['name']} (${h['days']} day${h['days'] == 1 ? '' : 's'}) will be removed. Attendance can be taken on those days again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await _post('academics/holidays', {'action': 'delete', 'ids': h['ids']});
  }

  Future<void> _locationForm() async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _LocationForm(),
    );
    if (r == null) return;
    await _post('attendance/locations', {'action': 'add', ...r});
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
    if (ok == true) await _post('attendance/locations', {'action': 'delete', 'id': l['id']});
  }

  Widget _holidaysTab() {
    final cs = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      PickField<int>(
        value: _sessionId,
        decoration: const InputDecoration(labelText: 'Session'),
        items: [for (final s in _sessions) DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))],
        onChanged: _busy
            ? null
            : (v) {
                if (v == null) return;
                setState(() {
                  _sessionId = v;
                  _termId = null;
                });
                _reloadHolidays();
              },
      ),
      const SizedBox(height: 12),
      PickField<int>(
        value: _termsOfSession.any((t) => t['id'] == _termId) ? _termId : null,
        decoration: const InputDecoration(labelText: 'Term'),
        items: [for (final t in _termsOfSession) DropdownMenuItem(value: t['id'] as int, child: Text(t['name'].toString()))],
        onChanged: _busy
            ? null
            : (v) {
                if (v == null) return;
                setState(() => _termId = v);
                _reloadHolidays();
              },
      ),
      const SizedBox(height: 16),
      if (!_termDatesSet)
        const ErrorBox('This term has no start and end dates yet. Set them in Session and term first, then holidays for the term will show here.')
      else if (_holidays.isEmpty)
        const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No holidays in this term.')))
      else
        for (final h in _holidays)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: ListTile(
                leading: AccentIcon(Icons.beach_access, color: Colors.orange.shade700),
                title: Text(h['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(h['start_date'] == h['end_date']
                    ? _nice(h['start_date'].toString())
                    : '${_nice(h['start_date'].toString())} to ${_nice(h['end_date'].toString())}  (${h['days']} days)'),
                trailing: PopupMenuButton<String>(
                  enabled: !_busy,
                  onSelected: (v) => v == 'edit' ? _holidayForm(h) : _deleteHoliday(h),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
            ),
          ),
      if (_termDatesSet) Text('Attendance cannot be taken on a holiday.', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
    ]);
  }

  Widget _locationsTab() {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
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
                  Switch(
                    value: l['active'] == true,
                    onChanged: _busy ? null : (v) => _post('attendance/locations', {'action': 'toggle', 'id': l['id'], 'active': v}),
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
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final onHolidays = _tabs.index == 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Holidays and locations'),
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Holidays'), Tab(text: 'Locations')]),
      ),
      floatingActionButton: (_loading || _error != null)
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : () => onHolidays ? _holidayForm() : _locationForm(),
              icon: const Icon(Icons.add),
              label: Text(onHolidays ? 'Add holiday' : 'Add location'),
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
              : TabBarView(controller: _tabs, children: [_holidaysTab(), _locationsTab()]),
    );
  }
}

class _HolidayForm extends StatefulWidget {
  final Map<String, dynamic>? holiday;
  const _HolidayForm({this.holiday});

  @override
  State<_HolidayForm> createState() => _HolidayFormState();
}

class _HolidayFormState extends State<_HolidayForm> {
  late final TextEditingController _name;
  DateTime? _start;
  DateTime? _end;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final h = widget.holiday;
    _name = TextEditingController(text: h?['name']?.toString() ?? '');
    _start = _parse(h?['start_date']?.toString());
    _end = _parse(h?['end_date']?.toString());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final init = (start ? _start : _end) ?? _start ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: init.year < 2000 ? DateTime.now() : init,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) {
      setState(() {
        if (start) {
          _start = d;
          if (_end != null && _end!.isBefore(d)) _end = null;
        } else {
          _end = d;
        }
      });
    }
  }

  void _save() {
    final n = _name.text.trim();
    if (n.isEmpty) return setState(() => _problem = 'Enter the holiday name.');
    if (_start == null) return setState(() => _problem = 'Choose the start date.');
    if (_end != null && _end!.isBefore(_start!)) return setState(() => _problem = 'The end date cannot be before the start date.');
    Navigator.pop(context, {'name': n, 'start_date': _ymd(_start!), 'end_date': _ymd(_end ?? _start!)});
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.holiday == null ? 'Add holiday' : 'Edit holiday', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: _name, maxLength: 255, decoration: const InputDecoration(labelText: 'Holiday name')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _pick(true),
            icon: const Icon(Icons.event),
            label: Text('Start: ${_start == null ? 'choose a date' : _nice(_ymd(_start!))}'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _pick(false),
            icon: const Icon(Icons.event_available),
            label: Text('End: ${_end == null ? 'same day (optional)' : _nice(_ymd(_end!))}'),
          ),
          if (_problem != null) ...[const SizedBox(height: 12), ErrorBox(_problem!)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ]),
      ),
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
