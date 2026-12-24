import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'campus_widgets.dart';
import 'fees_screen.dart' show naira;
import 'rk_kit.dart';
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// Transport: bus routes with driver, times and fee, and which student rides which route this term
/// (website transport/routes.php and transport/subscriptions.php). Admin only.
class TransportScreen extends ConsumerStatefulWidget {
  const TransportScreen({super.key});

  @override
  ConsumerState<TransportScreen> createState() => _TransportScreenState();
}

class _TransportScreenState extends ConsumerState<TransportScreen> {
  List<Map<String, dynamic>> _routes = [], _drivers = [], _subs = [];
  int _tab = 0;
  bool _loading = true, _busy = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _maps(dynamic l) => ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'transport/overview') as Map);
      _routes = _maps(d['routes']);
      _drivers = _maps(d['drivers']);
      _subs = _maps(d['subscriptions']);
    } catch (e) {
      _error = campusMsg(e, 'Could not load transport. Check your connection.');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _post(String path, Map<String, dynamic> body, String fallback) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await _ctrl.authed('POST', path, body: body);
      _say(r is Map && r['message'] != null ? '${r['message']}' : 'Done.');
      await _load();
    } catch (e) {
      _say(campusMsg(e, fallback));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _editRoute([Map<String, dynamic>? route]) async {
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RouteSheet(route: route, drivers: _drivers),
    );
    if (r != null) await _post('transport/route/save', r, 'Could not save the route.');
  }

  Future<void> _deleteRoute(Map<String, dynamic> r) async {
    final ok = await rkConfirm(context,
        title: 'Delete ${r['name']}?', text: 'The route is removed. A route that still has students on it cannot be deleted.', action: 'Delete', icon: Icons.delete_outline, danger: true);
    if (ok) await _post('transport/route/delete', {'id': r['id']}, 'Could not delete the route.');
  }

  Future<void> _assign() async {
    if (_routes.isEmpty) return _say('Add a route first.');
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AssignSheet(routes: _routes),
    );
    if (r != null) await _post('transport/assign', r, 'Could not assign the student.');
  }

  Future<void> _remove(Map<String, dynamic> s) async {
    final ok = await rkConfirm(context,
        title: 'Take ${s['student']} off the bus?', text: 'The student is removed from ${s['route']}.', action: 'Remove', icon: Icons.person_remove_outlined, danger: true);
    if (ok) await _post('transport/unassign', {'id': s['id']}, 'Could not remove the student.');
  }

  Widget _routesTab() {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 90), children: [
      if (_routes.isEmpty) const RkEmpty('No routes yet. Tap Add route.', icon: Icons.directions_bus),
      for (final r in _routes)
        RkCard(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          onTap: () => _editRoute(r),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              RkTile(Icons.route, color: accentAt(_routes.indexOf(r))),
              const SizedBox(width: 12),
              Expanded(child: Text('${r['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
              Text(naira(_n(r['fee'])), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              IconButton(tooltip: 'Delete', icon: Icon(Icons.delete_outline, color: cs.error), onPressed: () => _deleteRoute(r)),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              '${r['driver']}'.isEmpty ? RkPill('No driver', cs.error) : RkPill('${r['driver']}', cs.primary),
              if ('${r['pickup']}'.isNotEmpty || '${r['dropoff']}'.isNotEmpty) RkPill('${r['pickup']} - ${r['dropoff']}', cs.outline),
              RkPill('${r['passengers']} students', cs.outline),
            ]),
          ]),
        ),
    ]);
  }

  Widget _studentsTab() {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 90), children: [
      if (_subs.isEmpty) const RkEmpty('No student is on a bus yet. Tap Assign student.', icon: Icons.person_outline),
      for (final s in _subs)
        RkCard(
          margin: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            PersonAvatar(photoUrl: null, name: '${s['student']}', radius: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s['student']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text('${s['class']}  |  ${s['reg_number']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 4),
                RkPill('${s['route']}', cs.primary),
              ]),
            ),
            IconButton(tooltip: 'Remove', icon: Icon(Icons.close, color: cs.error), onPressed: () => _remove(s)),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: _loading || _error != null
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : (_tab == 0 ? () => _editRoute() : _assign),
              icon: Icon(_tab == 0 ? Icons.add : Icons.person_add),
              label: Text(_tab == 0 ? 'Add route' : 'Assign student'),
            ),
      body: Column(children: [
        RkHeader('Transport',
            subtitle: 'Bus routes and who rides them',
            trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.directions_bus_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            )),
        RkPillTabs(labels: const ['Routes', 'Students'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : RefreshIndicator(onRefresh: _load, child: _tab == 0 ? _routesTab() : _studentsTab()),
        ),
      ]),
    );
  }
}

Widget _pad(BuildContext context, List<Widget> children) => SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );

class _RouteSheet extends StatefulWidget {
  final Map<String, dynamic>? route;
  final List<Map<String, dynamic>> drivers;
  const _RouteSheet({required this.route, required this.drivers});

  @override
  State<_RouteSheet> createState() => _RouteSheetState();
}

class _RouteSheetState extends State<_RouteSheet> {
  late final _name = TextEditingController(text: '${widget.route?['name'] ?? ''}');
  late final _fee = TextEditingController(text: widget.route == null ? '' : '${_n(widget.route!['fee']).toStringAsFixed(0)}');
  late String _pickup = '${widget.route?['pickup'] ?? ''}';
  late String _dropoff = '${widget.route?['dropoff'] ?? ''}';
  late int _driver = (widget.route?['driver_id'] as num?)?.toInt() ?? 0;
  String? _error;

  Future<void> _time(bool pickup) async {
    final cur = pickup ? _pickup : _dropoff;
    final parts = cur.split(':');
    final init = parts.length >= 2 ? TimeOfDay(hour: int.tryParse(parts[0]) ?? 7, minute: int.tryParse(parts[1]) ?? 0) : const TimeOfDay(hour: 7, minute: 0);
    final p = await showTimePicker(context: context, initialTime: init);
    if (p == null) return;
    final v = '${p.hour.toString().padLeft(2, '0')}:${p.minute.toString().padLeft(2, '0')}';
    setState(() => pickup ? _pickup = v : _dropoff = v);
  }

  void _save() {
    final fee = double.tryParse(_fee.text.trim());
    if (_name.text.trim().isEmpty) return setState(() => _error = 'Enter the route name.');
    if (fee == null || fee < 0) return setState(() => _error = 'Enter the fee per term.');
    Navigator.pop(context, {
      'id': widget.route?['id'] ?? 0,
      'route_name': _name.text.trim(),
      'fee': fee,
      'driver_id': _driver,
      'pickup_time': _pickup,
      'dropoff_time': _dropoff,
    });
  }

  @override
  Widget build(BuildContext context) {
    final ids = widget.drivers.map((d) => (d['id'] as num).toInt()).toSet();
    return _pad(context, [
      RkSheetTop(Icons.route, widget.route == null ? 'Add route' : 'Edit route'),
      const SizedBox(height: 14),
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'Route name'), textCapitalization: TextCapitalization.words),
      const SizedBox(height: 12),
      TextField(controller: _fee, decoration: const InputDecoration(labelText: 'Fee per term (naira)'), keyboardType: const TextInputType.numberWithOptions(decimal: true)),
      const SizedBox(height: 12),
      DropdownButtonFormField<int>(
        value: ids.contains(_driver) ? _driver : 0,
        decoration: const InputDecoration(labelText: 'Driver'),
        items: [
          const DropdownMenuItem(value: 0, child: Text('No driver yet')),
          for (final d in widget.drivers) DropdownMenuItem(value: (d['id'] as num).toInt(), child: Text('${d['name']}')),
        ],
        onChanged: (v) => setState(() => _driver = v ?? 0),
      ),
      if (widget.drivers.isEmpty) const Padding(padding: EdgeInsets.only(top: 6), child: Text('No staff member has the driver role yet.', style: TextStyle(fontSize: 12))),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => _time(true), icon: const Icon(Icons.wb_sunny_outlined), label: Text(_pickup.isEmpty ? 'Pickup time' : 'Pickup $_pickup'))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(onPressed: () => _time(false), icon: const Icon(Icons.nights_stay_outlined), label: Text(_dropoff.isEmpty ? 'Drop-off time' : 'Drop-off $_dropoff'))),
      ]),
      if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
      const SizedBox(height: 16),
      RkButton('Save route', icon: Icons.check, onPressed: _save),
    ]);
  }
}

class _AssignSheet extends StatefulWidget {
  final List<Map<String, dynamic>> routes;
  const _AssignSheet({required this.routes});

  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  Map<String, dynamic>? _student;
  int? _route;
  String? _error;

  void _save() {
    if (_student == null) return setState(() => _error = 'Choose a student.');
    if (_route == null) return setState(() => _error = 'Choose a route.');
    Navigator.pop(context, {'student_id': _student!['id'], 'route_id': _route});
  }

  @override
  Widget build(BuildContext context) {
    return _pad(context, [
      const RkSheetTop(Icons.directions_bus, 'Assign student', subtitle: 'For the current session and term'),
      const SizedBox(height: 14),
      CampusStudentPicker(path: 'transport/students', selected: _student, onChanged: (s) => setState(() => _student = s)),
      const SizedBox(height: 12),
      DropdownButtonFormField<int>(
        value: _route,
        decoration: const InputDecoration(labelText: 'Route'),
        items: [for (final r in widget.routes) DropdownMenuItem(value: (r['id'] as num).toInt(), child: Text('${r['name']}  |  ${naira(_n(r['fee']))}'))],
        onChanged: (v) => setState(() => _route = v),
      ),
      if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
      const SizedBox(height: 16),
      RkButton('Assign', icon: Icons.check, onPressed: _save),
    ]);
  }
}
