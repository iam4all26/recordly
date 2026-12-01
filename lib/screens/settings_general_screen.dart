import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'settings_widgets.dart';
import 'widgets.dart';

const _kTestExam = 'Test + Exam';

/// General school settings (admin only). Same rules as the website's settings page.
class GeneralSettingsScreen extends ConsumerStatefulWidget {
  const GeneralSettingsScreen({super.key});

  @override
  ConsumerState<GeneralSettingsScreen> createState() => _GeneralSettingsScreenState();
}

class _GeneralSettingsScreenState extends ConsumerState<GeneralSettingsScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;

  // Choices from the server
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _terms = [];
  List<String> _assessmentTypes = [];
  List<String> _periodTypes = [];
  List<String> _attendanceModes = [];
  List<String> _allDays = [];

  // Text fields
  final _name = TextEditingController();
  final _motto = TextEditingController();
  final _address = TextEditingController();
  final _type = TextEditingController();
  final _prefix = TextEditingController();
  final _maxCa1 = TextEditingController();
  final _maxCa2 = TextEditingController();
  final _maxExam = TextEditingController();
  final _nomenclature = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _radius = TextEditingController();

  // Other fields
  String _assessment = _kTestExam;
  String _periodType = 'Term';
  int? _session;
  int? _term;
  String _start = '08:00';
  String _end = '16:00';
  String _late = '08:15';
  Set<String> _days = {};
  bool _otp = false;
  bool _loan = false;
  bool _lock = false;
  String _mode = 'standard';
  String? _logoUrl;
  String? _signatureUrl;
  bool _uploadingLogo = false;
  bool _uploadingSignature = false;

  /// What the server last gave us, in the same shape as [_current].
  String _original = '';

  List<TextEditingController> get _controllers =>
      [_name, _motto, _address, _type, _prefix, _maxCa1, _maxCa2, _maxExam, _nomenclature, _lat, _lng, _radius];

  @override
  void initState() {
    super.initState();
    for (final c in _controllers) {
      c.addListener(_changed);
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  int? _intOrNull(String s) => s.trim().isEmpty ? null : int.tryParse(s.trim());

  Map<String, dynamic> _current() {
    final ordered = _allDays.where(_days.contains).toList();
    return {
      'school_name': _name.text.trim(),
      'school_motto': _motto.text.trim(),
      'school_address': _address.text.trim(),
      'school_type': _type.text.trim(),
      'school_prefix': _prefix.text.trim(),
      'assessment_type': _assessment,
      'max_ca1': _intOrNull(_maxCa1.text),
      'max_ca2': _assessment == _kTestExam ? null : _intOrNull(_maxCa2.text),
      'max_exam': _intOrNull(_maxExam.text),
      'academic_period_type': _periodType,
      'period_nomenclature': _nomenclature.text.trim(),
      'current_session': _session,
      'current_term': _term,
      'official_start_time': _start,
      'official_end_time': _end,
      'late_arrival_cutoff': _late,
      'working_days': ordered,
      'otp_enabled': _otp,
      'allow_loan': _loan,
      'login_restriction': _lock,
      'attendance_mode': _mode,
      'school_latitude': _lat.text.trim().isEmpty ? null : _lat.text.trim(),
      'school_longitude': _lng.text.trim().isEmpty ? null : _lng.text.trim(),
      'allowed_radius': _intOrNull(_radius.text) ?? 100,
    };
  }

  bool get _dirty => !_loading && jsonEncode(_current()) != _original;

  Map<String, dynamic> _asMap(dynamic v) => Map<String, dynamic>.from(v as Map);
  List<Map<String, dynamic>> _mapList(dynamic v) =>
      ((v as List?) ?? const []).map((e) => _asMap(e)).toList();
  List<String> _strList(dynamic v) => ((v as List?) ?? const []).map((e) => e.toString()).toList();

  void _apply(Map<String, dynamic> data) {
    final v = _asMap(data['values']);
    final o = _asMap(data['options']);
    _sessions = _mapList(o['sessions']);
    _terms = _mapList(o['terms']);
    _assessmentTypes = _strList(o['assessment_types']);
    _periodTypes = _strList(o['period_types']);
    _attendanceModes = _strList(o['attendance_modes']);
    _allDays = _strList(o['days']);

    for (final c in _controllers) {
      c.removeListener(_changed);
    }
    _name.text = (v['school_name'] ?? '').toString();
    _motto.text = (v['school_motto'] ?? '').toString();
    _address.text = (v['school_address'] ?? '').toString();
    _type.text = (v['school_type'] ?? '').toString();
    _prefix.text = (v['school_prefix'] ?? '').toString();
    _maxCa1.text = v['max_ca1']?.toString() ?? '';
    _maxCa2.text = v['max_ca2']?.toString() ?? '';
    _maxExam.text = v['max_exam']?.toString() ?? '';
    _nomenclature.text = (v['period_nomenclature'] ?? '').toString();
    _lat.text = v['school_latitude']?.toString() ?? '';
    _lng.text = v['school_longitude']?.toString() ?? '';
    _radius.text = (v['allowed_radius'] ?? 100).toString();
    for (final c in _controllers) {
      c.addListener(_changed);
    }

    _assessment = (v['assessment_type'] ?? _kTestExam).toString();
    _periodType = (v['academic_period_type'] ?? 'Term').toString();
    _session = v['current_session'] as int?;
    _term = v['current_term'] as int?;
    _start = (v['official_start_time'] ?? '08:00').toString();
    _end = (v['official_end_time'] ?? '16:00').toString();
    _late = (v['late_arrival_cutoff'] ?? '08:15').toString();
    _days = _strList(v['working_days']).toSet();
    _otp = v['otp_enabled'] == true;
    _loan = v['allow_loan'] == true;
    _lock = v['login_restriction'] == true;
    _mode = (v['attendance_mode'] ?? 'standard').toString();
    _logoUrl = v['logo_url'] as String?;
    _signatureUrl = v['signature_url'] as String?;
    _original = jsonEncode(_current());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'settings/general');
      if (!mounted) return;
      setState(() {
        _apply(_asMap(d));
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadTerms(int sessionId) async {
    try {
      final d = await ref
          .read(appProvider.notifier)
          .authed('GET', 'settings/terms', query: {'session_id': sessionId});
      if (!mounted) return;
      setState(() {
        _terms = _mapList(_asMap(d)['terms']);
        if (!_terms.any((t) => t['id'] == _term)) _term = null;
      });
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  String _sessionName(int? id) {
    for (final s in _sessions) {
      if (s['id'] == id) return s['name'].toString();
    }
    return 'None';
  }

  /// Only the fields that changed.
  Map<String, dynamic> _diff() {
    final now = _current();
    final before = _asMap(jsonDecode(_original));
    final out = <String, dynamic>{};
    for (final k in now.keys) {
      if (jsonEncode(now[k]) != jsonEncode(before[k])) out[k] = now[k];
    }
    // The server needs both together so it can check the term belongs to the session.
    if (out.containsKey('current_session') || out.containsKey('current_term')) {
      out['current_session'] = now['current_session'];
      out['current_term'] = now['current_term'];
    }
    return out;
  }

  String? _validate() {
    if (_name.text.trim().isEmpty) return 'Enter the school name.';
    final p = _prefix.text.trim();
    if (p.isNotEmpty && !RegExp(r'^[A-Za-z0-9]+$').hasMatch(p)) {
      return 'The registration prefix can only have letters and numbers.';
    }
    if (_nomenclature.text.trim().isEmpty) return 'Enter the period label (for example Term).';
    if (_start.compareTo(_end) >= 0) return 'The close time must be after the start time.';
    final r = _intOrNull(_radius.text);
    if (r != null && (r < 10 || r > 5000)) return 'The allowed radius must be between 10 and 5000 metres.';
    final la = _lat.text.trim(), lo = _lng.text.trim();
    if (la.isNotEmpty) {
      final x = double.tryParse(la);
      if (x == null || x.abs() > 90) return 'Enter a valid latitude.';
    }
    if (lo.isNotEmpty) {
      final x = double.tryParse(lo);
      if (x == null || x.abs() > 180) return 'Enter a valid longitude.';
    }
    return null;
  }

  Future<bool> _confirmImpact(Map<String, dynamic> diff) async {
    final lines = <String>[];
    if (diff.containsKey('current_session')) {
      lines.add('The active session or period changes. The whole school will use it straight away.');
    } else if (diff.containsKey('current_term')) {
      lines.add('The active period changes. The whole school will use it straight away.');
    }
    if (diff.containsKey('school_prefix')) {
      lines.add('The registration prefix changes. Only new registration numbers use it.');
    }
    if (diff.containsKey('assessment_type') ||
        diff.containsKey('max_ca1') ||
        diff.containsKey('max_ca2') ||
        diff.containsKey('max_exam')) {
      lines.add('The assessment format or score limits change. Check existing scores before the next report.');
    }
    if (diff['login_restriction'] == true) {
      lines.add('Lockdown mode is on. Only admins can sign in.');
    }
    if (lines.isEmpty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm changes'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(l))],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save changes')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final problem = _validate();
    if (problem != null) {
      _snack(problem);
      return;
    }
    final diff = _diff();
    if (diff.isEmpty) return;
    if (!await _confirmImpact(diff)) return;
    setState(() => _saving = true);
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'settings/general', body: diff);
      if (!mounted) return;
      setState(() {
        _apply(_asMap(d));
        _saving = false;
      });
      _snack('Settings saved.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(e.message);
    }
  }

  Future<void> _pickImage(String kind) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) {
      _snack('That picture could not be read. Try another one.');
      return;
    }
    if (bytes.length > 3 * 1024 * 1024) {
      _snack('The picture is too large. Choose one under 3 MB.');
      return;
    }
    setState(() => kind == 'logo' ? _uploadingLogo = true : _uploadingSignature = true);
    try {
      final d = await ref.read(appProvider.notifier).authedUpload('settings/image',
          fileField: 'file', bytes: bytes, filename: f.name, fields: {'kind': kind});
      if (!mounted) return;
      final url = _asMap(d)['url'] as String?;
      setState(() {
        if (kind == 'logo') {
          _logoUrl = url;
          _uploadingLogo = false;
        } else {
          _signatureUrl = url;
          _uploadingSignature = false;
        }
      });
      _snack(kind == 'logo' ? 'Logo updated.' : 'Signature updated.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => kind == 'logo' ? _uploadingLogo = false : _uploadingSignature = false);
      _snack(e.message);
    }
  }

  Future<void> _useMyLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _snack('Turn on your phone location (GPS) and try again.');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _snack('Location permission is needed. Allow it in your phone settings.');
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
      _lat.text = p.latitude.toStringAsFixed(7);
      _lng.text = p.longitude.toStringAsFixed(7);
    } catch (_) {
      _snack('Could not get your location. Try again outside or near a window.');
    }
  }

  Future<bool> _confirmDiscard() async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('You have changes that are not saved.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
        ],
      ),
    );
    return r == true;
  }

  Widget _imageRow(String label, String hint, String? url, bool busy, String kind) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: url == null || url.isEmpty
              ? Icon(Icons.image_outlined, color: cs.onSurfaceVariant)
              : Image.network(url, fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, color: cs.onSurfaceVariant)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(hint, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ]),
        ),
        busy
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
            : OutlinedButton(
                // The theme makes buttons full width; inside a row that squeezes the text, so set a small width.
                style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44)),
                onPressed: () => _pickImage(kind),
                child: Text(url == null || url.isEmpty ? 'Upload' : 'Change'),
              ),
      ]),
    );
  }

  Widget _gap() => const SizedBox(height: 12);

  Widget _numberField(TextEditingController c, String label, {String? helper}) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: label, helperText: helper),
      );

  @override
  Widget build(BuildContext context) {
    final testExam = _assessment == _kTestExam;
    final dirty = _dirty;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('General settings')),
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
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      SettingsGroup(title: 'School profile', children: [
                        TextField(
                            controller: _name,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(labelText: 'School name')),
                        _gap(),
                        TextField(
                            controller: _motto,
                            decoration: const InputDecoration(labelText: 'Motto')),
                        _gap(),
                        TextField(
                            controller: _type,
                            decoration: const InputDecoration(
                                labelText: 'School type', helperText: 'For example Primary, Secondary')),
                        _gap(),
                        TextField(
                            controller: _address,
                            minLines: 2,
                            maxLines: 4,
                            decoration: const InputDecoration(labelText: 'Address')),
                        _gap(),
                        TextField(
                            controller: _prefix,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                                labelText: 'Registration prefix',
                                helperText: 'Letters and numbers. Only new registration numbers use it.')),
                      ]),
                      SettingsGroup(
                          title: 'Branding',
                          hint: 'A picture is saved as soon as you choose it. JPG, PNG, GIF or WEBP, under 3 MB.',
                          children: [
                            _imageRow('School logo', 'Shown in the app and on reports', _logoUrl,
                                _uploadingLogo, 'logo'),
                            _imageRow('Signature', 'Printed on report sheets', _signatureUrl,
                                _uploadingSignature, 'signature'),
                          ]),
                      SettingsGroup(title: 'Academic', children: [
                        PickField<String>(
                          value: _periodType,
                          decoration: const InputDecoration(labelText: 'Academic structure'),
                          items: [for (final p in _periodTypes) DropdownMenuItem(value: p, child: Text(p))],
                          onChanged: (v) => setState(() => _periodType = v ?? _periodType),
                        ),
                        _gap(),
                        TextField(
                            controller: _nomenclature,
                            decoration: const InputDecoration(
                                labelText: 'Period label',
                                helperText: 'What a period is called: Term, Month, Wata')),
                        _gap(),
                        PickField<int>(
                          value: _session,
                          decoration: const InputDecoration(labelText: 'Active session'),
                          items: [
                            for (final s in _sessions)
                              DropdownMenuItem(value: s['id'] as int, child: Text(s['name'].toString()))
                          ],
                          onChanged: (v) {
                            if (v == null || v == _session) return;
                            setState(() {
                              _session = v;
                              _term = null;
                              _terms = [];
                            });
                            _loadTerms(v);
                          },
                        ),
                        _gap(),
                        PickField<int>(
                          value: _term,
                          decoration: InputDecoration(
                              labelText: 'Active ${_nomenclature.text.trim().isEmpty ? 'period' : _nomenclature.text.trim().toLowerCase()}'),
                          items: [
                            for (final t in _terms)
                              DropdownMenuItem(value: t['id'] as int, child: Text(t['name'].toString()))
                          ],
                          onChanged: _session == null ? null : (v) => setState(() => _term = v),
                        ),
                        if (_session != null && _terms.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('No periods yet for ${_sessionName(_session)}.',
                                style: Theme.of(context).textTheme.bodySmall),
                          ),
                        _gap(),
                        PickField<String>(
                          value: _assessment,
                          decoration: const InputDecoration(labelText: 'Assessment format'),
                          items: [for (final a in _assessmentTypes) DropdownMenuItem(value: a, child: Text(a))],
                          onChanged: (v) => setState(() => _assessment = v ?? _assessment),
                        ),
                        _gap(),
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: _numberField(_maxCa1, testExam ? 'Test max' : '1st C.A max')),
                          if (!testExam) ...[
                            const SizedBox(width: 10),
                            Expanded(child: _numberField(_maxCa2, '2nd C.A max')),
                          ],
                          const SizedBox(width: 10),
                          Expanded(child: _numberField(_maxExam, 'Exam max')),
                        ]),
                      ]),
                      SettingsGroup(title: 'Schedule', hint: 'Used for staff attendance and lateness.', children: [
                        Row(children: [
                          Expanded(
                              child: TimeField(
                                  label: 'Opens', value: _start, onChanged: (v) => setState(() => _start = v))),
                          const SizedBox(width: 10),
                          Expanded(
                              child: TimeField(
                                  label: 'Closes', value: _end, onChanged: (v) => setState(() => _end = v))),
                        ]),
                        _gap(),
                        TimeField(
                            label: 'Late after',
                            value: _late,
                            onChanged: (v) => setState(() => _late = v)),
                        _gap(),
                        Text('Open days', style: Theme.of(context).textTheme.labelLarge),
                        const SizedBox(height: 6),
                        DayChips(
                            days: _allDays,
                            selected: _days,
                            onChanged: (s) => setState(() => _days = s)),
                      ]),
                      SettingsGroup(
                          title: 'Attendance location',
                          hint: 'Staff must be within the radius of this point to sign in.',
                          children: [
                            PickField<String>(
                              value: _mode,
                              decoration: const InputDecoration(labelText: 'Attendance mode'),
                              items: [
                                for (final m in _attendanceModes)
                                  DropdownMenuItem(
                                      value: m,
                                      child: Text(m == 'multi_location' ? 'Multiple locations' : 'Standard (one location)'))
                              ],
                              onChanged: (v) => setState(() => _mode = v ?? _mode),
                            ),
                            _gap(),
                            Row(children: [
                              Expanded(
                                child: TextField(
                                    controller: _lat,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                    decoration: const InputDecoration(labelText: 'Latitude')),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                    controller: _lng,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                    decoration: const InputDecoration(labelText: 'Longitude')),
                              ),
                            ]),
                            _gap(),
                            _numberField(_radius, 'Allowed radius (metres)', helper: '10 to 5000'),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: _useMyLocation,
                                icon: const Icon(Icons.my_location),
                                label: const Text('Use my current location'),
                              ),
                            ),
                          ]),
                      SettingsGroup(title: 'System controls', children: [
                        SwitchRow(
                            title: 'Admin OTP',
                            subtitle: 'Email verification on login',
                            value: _otp,
                            onChanged: (v) => setState(() => _otp = v)),
                        SwitchRow(
                            title: 'Staff loans',
                            subtitle: 'Allow loan requests',
                            value: _loan,
                            onChanged: (v) => setState(() => _loan = v)),
                        SwitchRow(
                            title: 'Lockdown mode',
                            subtitle: 'Only admins can login',
                            value: _lock,
                            onChanged: (v) => setState(() => _lock = v)),
                      ]),
                    ],
                  ),
        bottomNavigationBar: _loading || _error != null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    onPressed: (dirty && !_saving) ? _save : null,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : Text(dirty ? 'Save changes' : 'No changes'),
                  ),
                ),
              ),
      ),
    );
  }
}
