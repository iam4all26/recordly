import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'admit_student_screen.dart';
import 'fees_screen.dart' show naira;
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Future<bool> _confirm(BuildContext context, String title, String body, String yes) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
      ],
    ),
  );
  return ok == true;
}

Widget _photo(String? url, double size, IconData fallback, {String title = ''}) => Builder(
      builder: (context) {
        final pic = ClipRRect(
          borderRadius: BorderRadius.circular(size / 2),
          child: SizedBox(
            width: size,
            height: size,
            child: url == null
                ? Container(color: Colors.black12, child: Icon(fallback))
                : CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: Colors.black12, child: Icon(fallback))),
          ),
        );
        if (url == null) return pic;
        return GestureDetector(onTap: () => showPhotoZoom(context, url, title: title), child: pic);
      },
    );

// ------------------------------------------------------------------ Student overview

class StudentOverviewScreen extends ConsumerStatefulWidget {
  const StudentOverviewScreen({super.key});

  @override
  ConsumerState<StudentOverviewScreen> createState() => _StudentOverviewScreenState();
}

class _StudentOverviewScreenState extends ConsumerState<StudentOverviewScreen> {
  List<Map<String, dynamic>> _sessions = [], _sections = [], _classes = [];
  Map<String, dynamic> _totals = {};
  int? _sid, _secId;
  bool _loading = true;
  String? _error;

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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'students/overview', query: {if (_sid != null) 'session_id': _sid, if (_secId != null) 'section_id': _secId}) as Map);
      _sessions = _maps(d['sessions']);
      _sections = _maps(d['sections']);
      _classes = _maps(d['classes']);
      _totals = Map<String, dynamic>.from(d['totals'] as Map);
      _sid = _i(d['session_id']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Widget _stat(String label, dynamic v, IconData icon, Color c, {bool strong = false}) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          color: strong ? null : cs.surface,
          gradient: strong ? brandGradient(cs) : null,
          borderRadius: BorderRadius.circular(18),
          border: strong ? null : Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Column(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: strong ? Colors.white.withValues(alpha: 0.22) : c.withValues(alpha: 0.14), shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: strong ? Colors.white : c),
          ),
          const SizedBox(height: 6),
          Text('$v', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: strong ? Colors.white : cs.onSurface)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: strong ? Colors.white70 : cs.onSurfaceVariant)),
        ]),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return CurvedHeader(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
      curve: 24,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Material(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Student Overview', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Students and classes summary', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.school_outlined, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _header(context),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(14, 4, 14, 24), children: [
              Row(children: [
                Expanded(
                  child: PickCard<int>(
                    label: 'Session',
                    icon: Icons.calendar_month_outlined,
                    value: _sid,
                    items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
                    onChanged: (v) {
                      _sid = v;
                      _load();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PickCard<int?>(
                    label: 'Section',
                    icon: Icons.layers_outlined,
                    value: _secId,
                    items: [const DropdownMenuItem<int?>(value: null, child: Text('All sections')), for (final s in _sections) DropdownMenuItem<int?>(value: _i(s['id']), child: Text('${s['name']}'))],
                    onChanged: (v) {
                      _secId = v;
                      _load();
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _error == null) ...[
                Row(children: [
                  _stat('Students', _totals['students'], Icons.groups_2_outlined, cs.primary, strong: true),
                  const SizedBox(width: 8),
                  _stat('Boys', _totals['males'], Icons.male, Colors.blue.shade600),
                  const SizedBox(width: 8),
                  _stat('Girls', _totals['females'], Icons.female, Colors.pink.shade400),
                  const SizedBox(width: 8),
                  _stat('Classes', _totals['classes'], Icons.menu_book_outlined, Colors.orange.shade700),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  Icon(Icons.bar_chart_rounded, color: cs.primary),
                  const SizedBox(width: 8),
                  Text('Students by Class', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 10),
                if (_classes.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No students for this session yet.'))),
                for (final c in _classes)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                    ),
                    child: Row(children: [
                      ColorTile(Icons.school_outlined, color: cs.primary, size: 42),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${c['class']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          Text('${c['section'] ?? 'No section'}  ·  ${c['males']} boys, ${c['females']} girls', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        constraints: const BoxConstraints(minWidth: 40),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                        child: Text('${c['total']}', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: cs.primary)),
                      ),
                    ]),
                  ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Review applications

class ApplicationsScreen extends ConsumerStatefulWidget {
  const ApplicationsScreen({super.key});

  @override
  ConsumerState<ApplicationsScreen> createState() => _ApplicationsScreenState();
}

class _ApplicationsScreenState extends ConsumerState<ApplicationsScreen> {
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _counts = {};
  String _status = 'pending';
  bool _loading = true;
  String? _error;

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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'applications', query: {'status': _status}) as Map);
      _rows = _maps(d['applications']);
      _counts = Map<String, dynamic>.from(d['counts'] as Map);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _act(String path, int id) async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: {'id': id}) as Map);
      if (mounted) _say(context, '${d['message']}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not complete. Check your connection.');
    }
  }

  Future<void> _admit(Map<String, dynamic> a) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AdmitStudentScreen(
        fromApplication: _i(a['id']),
        prefill: {'name': a['name'], 'dob': a['dob'], 'parent_name': a['parent_name'], 'contact': a['parent_phone'], 'address': a['address'], 'class_id': a['class_id']},
      ),
    ));
    if (mounted) _load();
  }

  String _date(dynamic v) => '${v ?? ''}'.length >= 10 ? '${v}'.substring(0, 10) : '${v ?? ''}';

  Widget _line(BuildContext context, IconData icon, String text) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(children: [
        Icon(icon, size: 18, color: cs.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
      ]),
    );
  }

  Widget _pill(BuildContext context, IconData icon, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(22)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _detail(BuildContext context, IconData icon, String label, String value) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: cs.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(value, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35)),
          ]),
        ),
      ]),
    );
  }

  Widget _header(BuildContext context) {
    return CurvedHeader(
      padding: const EdgeInsets.fromLTRB(12, 0, 16, 26),
      curve: 24,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Material(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Review Admissions', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                Text('Manage student applications', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.school_outlined, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _statusTab(BuildContext context, String key, IconData icon, String label) {
    final cs = Theme.of(context).colorScheme;
    final on = _status == key;
    final text = key == 'all' ? label : '$label (${_counts[key] ?? 0})';
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          _status = key;
          _load();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: on ? cs.primary : cs.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? cs.primary : cs.outlineVariant.withValues(alpha: 0.7)),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 20, color: on ? cs.onPrimary : cs.primary),
            const SizedBox(width: 8),
            Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: on ? cs.onPrimary : cs.onSurface))),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _header(context),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
              Row(children: [
                _statusTab(context, 'pending', Icons.schedule, 'Pending'),
                const SizedBox(width: 10),
                _statusTab(context, 'approved', Icons.school_outlined, 'Admitted'),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _statusTab(context, 'declined', Icons.cancel_outlined, 'Declined'),
                const SizedBox(width: 10),
                _statusTab(context, 'all', Icons.layers_outlined, 'All'),
              ]),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _rows.isEmpty && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No applications here.'))),
              for (final a in _rows)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _photo(a['photo_url'] as String?, 76, Icons.person, title: '${a['name']}'),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${a['name']}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                          _line(context, Icons.school_outlined, '${a['class'] ?? 'Class not found'}   |   ${a['gender']}'),
                          _line(context, Icons.cake_outlined, 'Born: ${a['dob']}'),
                          _line(context, Icons.phone_outlined, '${a['parent_name']}  -  ${a['parent_phone']}'),
                          if ('${a['parent_email'] ?? ''}'.isNotEmpty) _line(context, Icons.mail_outline, '${a['parent_email']}'),
                          _line(context, Icons.event_outlined, 'Applied: ${_date(a['created_at'])}${a['admitted_as'] != null ? '  |  Admitted as ${a['admitted_as']}' : ''}'),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (a['payment_status'] == 'paid') _pill(context, Icons.payments_outlined, 'Paid ${naira((a['amount_paid'] as num?) ?? 0)}', Colors.green.shade700),
                      if (a['payment_status'] == 'unpaid') _pill(context, Icons.money_off_outlined, 'Not paid', Colors.orange.shade800),
                      if (a['status'] == 'declined') _pill(context, Icons.cancel_outlined, 'Declined', Colors.red.shade600),
                    ]),
                    if ('${a['address'] ?? ''}'.isNotEmpty || '${a['last_school'] ?? ''}'.isNotEmpty || '${a['sickness'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Divider(color: cs.outlineVariant),
                    ],
                    if ('${a['address'] ?? ''}'.isNotEmpty) _detail(context, Icons.location_on_outlined, 'Address', '${a['address']}'),
                    if ('${a['last_school'] ?? ''}'.isNotEmpty) _detail(context, Icons.apartment_outlined, 'Last school', '${a['last_school']}'),
                    if ('${a['sickness'] ?? ''}'.isNotEmpty) _detail(context, Icons.medical_services_outlined, 'Health', '${a['sickness']}'),
                    const SizedBox(height: 14),
                    if (a['status'] == 'pending')
                      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        FilledButton.icon(onPressed: () => _admit(a), icon: const Icon(Icons.how_to_reg), label: const Text('Approve and admit')),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            if (await _confirm(context, 'Decline application?', 'Decline ${a['name']}\'s application? You can reopen it later.', 'Decline')) {
                              _act('applications/decline', _i(a['id']));
                            }
                          },
                          icon: const Icon(Icons.close),
                          label: const Text('Decline'),
                        ),
                      ]),
                    if (a['status'] == 'declined')
                      OutlinedButton.icon(
                        onPressed: () => _act('applications/reopen', _i(a['id'])),
                        icon: const Icon(Icons.restart_alt),
                        label: const Text('Move back to pending'),
                      ),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Prefects

const _suggested = [
  'Head Boy', 'Head Girl', 'Assistant Head Boy', 'Assistant Head Girl', 'Labour Prefect', 'Time Keeper',
  'Library Prefect', 'Sanitation Prefect', 'Social Prefect', 'Sports Prefect', 'Health Prefect',
];

class PrefectsScreen extends ConsumerStatefulWidget {
  const PrefectsScreen({super.key});

  @override
  ConsumerState<PrefectsScreen> createState() => _PrefectsScreenState();
}

class _PrefectsScreenState extends ConsumerState<PrefectsScreen> {
  List<Map<String, dynamic>> _sessions = [], _classes = [], _prefects = [];
  int? _sid, _currentSid;
  bool _loading = true;
  String? _error;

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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'prefects', query: {if (_sid != null) 'session_id': _sid}) as Map);
      _sessions = _maps(d['sessions']);
      _classes = _maps(d['classes']);
      _prefects = _maps(d['prefects']);
      _sid = _i(d['session_id']);
      _currentSid = _i(d['current_session_id']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _remove(Map<String, dynamic> p) async {
    if (!await _confirm(context, 'Remove role?', 'Remove ${p['name']} as ${p['role']}?', 'Remove')) return;
    try {
      await _ctrl.authed('POST', 'prefects/remove', body: {'id': _i(p['id'])});
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not remove. Check your connection.');
    }
  }

  Future<void> _assign() async {
    final done = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AssignSheet(classes: _classes),
    );
    if (done == true) {
      _sid = _currentSid;
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        CurvedHeader(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
          curve: 24,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Material(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.of(context).maybePop(),
                    child: const SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back, color: Colors.white)),
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(child: Text('Prefects', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.workspace_premium_outlined, color: Colors.white),
                ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 16), children: [
              PickCard<int>(
                value: _sid,
                label: 'Session',
                icon: Icons.calendar_month_outlined,
                items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}${_i(s['id']) == _currentSid ? ' (current)' : ''}'))],
                onChanged: (v) {
                  _sid = v;
                  _load();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _prefects.isEmpty && _error == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 36, 16, 16),
                  child: Column(children: [
                    Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), shape: BoxShape.circle),
                      child: Icon(Icons.workspace_premium, size: 58, color: cs.primary),
                    ),
                    const SizedBox(height: 18),
                    const Text('No prefects for this session yet.', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text('Assign student leadership roles such as Head Boy, Head Girl and other prefects.', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
                  ]),
                ),
              for (final p in _prefects)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  child: Row(children: [
                    _photo(p['photo_url'] as String?, 48, Icons.person, title: '${p['name']}'),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Row(children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                              child: Text('${p['role']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: cs.primary)),
                            ),
                          ),
                          if ('${p['class'] ?? ''}'.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Flexible(child: Text('${p['class']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))),
                          ],
                        ]),
                      ]),
                    ),
                    IconButton(icon: Icon(Icons.delete_outline, color: cs.error), onPressed: () => _remove(p)),
                  ]),
                ),
            ]),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(onPressed: _assign, icon: const Icon(Icons.add), label: const Text('Assign prefect')),
            ),
          ),
        ),
      ]),
    );
  }
}

class _AssignSheet extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> classes;
  const _AssignSheet({required this.classes});

  @override
  ConsumerState<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends ConsumerState<_AssignSheet> {
  List<Map<String, dynamic>> _students = [];
  int? _classId, _studentId;
  final _role = TextEditingController();
  bool _busy = false, _loadingStudents = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void dispose() {
    _role.dispose();
    super.dispose();
  }

  Future<void> _loadStudents(int classId) async {
    setState(() {
      _loadingStudents = true;
      _students = [];
      _studentId = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'prefects/students', query: {'class_id': classId}) as Map);
      _students = _maps(d['students']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load students.';
    }
    if (mounted) setState(() => _loadingStudents = false);
  }

  Future<void> _save() async {
    if (_studentId == null || _role.text.trim().isEmpty) {
      setState(() => _error = 'Choose a student and a role.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _ctrl.authed('POST', 'prefects/assign', body: {'student_id': _studentId, 'role': _role.text.trim()});
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
              child: Icon(Icons.groups_outlined, color: cs.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Assign Prefect', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Roles are added to the current session.', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: PickCard<int>(
                value: _classId,
                label: 'Class',
                icon: Icons.groups_outlined,
                hint: 'Class',
                items: [for (final c in widget.classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
                onChanged: (v) {
                  setState(() => _classId = v);
                  if (v != null) _loadStudents(v);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PickCard<int>(
                value: _studentId,
                label: _loadingStudents ? 'Loading...' : 'Student',
                icon: Icons.school_outlined,
                hint: 'Student',
                items: [for (final s in _students) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
                onChanged: (v) => setState(() => _studentId = v),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _role,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Role', hintText: 'e.g. Head Boy', prefixIcon: Icon(Icons.workspace_premium_outlined)),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in _suggested)
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(() => _role.text = r),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _role.text == r ? cs.primary.withValues(alpha: 0.14) : cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _role.text == r ? cs.primary : cs.outlineVariant),
                  ),
                  child: Text(r, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _role.text == r ? cs.primary : cs.onSurface)),
                ),
              ),
          ]),
          if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Cancel'))),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Assign'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
