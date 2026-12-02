import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'staff_form_screen.dart';
import 'staff_idcards_screen.dart';
import 'widgets.dart';

/// Staff accounts. Admin only.
class ManageStaffScreen extends ConsumerStatefulWidget {
  const ManageStaffScreen({super.key});

  @override
  ConsumerState<ManageStaffScreen> createState() => _ManageStaffScreenState();
}

class _ManageStaffScreenState extends ConsumerState<ManageStaffScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _staff = [];
  Map<String, dynamic> _options = {};
  bool _showDisabled = false;
  final _search = TextEditingController();
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _maps(dynamic v) =>
      ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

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
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'staff/list') as Map);
      _staff = _maps(d['staff']);
      _options = d;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open([Map<String, dynamic>? s]) async {
    final msg = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => StaffFormScreen(staff: s, options: _options),
    ));
    if (msg != null) _snack(msg);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final active = _staff.where((s) => s['status'] == 'active').toList();
    final disabled = _staff.where((s) => s['status'] != 'active').toList();
    final q = _q.toLowerCase();
    final shown = (_showDisabled ? disabled : active).where((s) {
      if (q.isEmpty) return true;
      return '${s['name']} ${s['username']} ${s['phone']} ${s['email']}'.toLowerCase().contains(q);
    }).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff'),
        actions: [
          if (!_loading && _error == null)
            IconButton(
              tooltip: 'ID cards',
              icon: const Icon(Icons.badge_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StaffIdCardsScreen(staff: _staff))),
            ),
        ],
      ),
      floatingActionButton: (_loading || _error != null)
          ? null
          : FloatingActionButton.extended(onPressed: () => _open(), icon: const Icon(Icons.person_add), label: const Text('Add staff')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
              : Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: TextField(
                      controller: _search,
                      onChanged: (v) => setState(() => _q = v.trim()),
                      decoration: InputDecoration(
                        hintText: 'Search name, username, phone or email',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _q.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  _search.clear();
                                  setState(() => _q = '');
                                },
                              ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                    child: SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(value: false, label: Text('Active (${active.length})')),
                        ButtonSegment(value: true, label: Text('Disabled (${disabled.length})')),
                      ],
                      selected: {_showDisabled},
                      onSelectionChanged: (v) => setState(() => _showDisabled = v.first),
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: shown.isEmpty
                          ? ListView(children: const [Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No staff found.')))])
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                              itemCount: shown.length,
                              itemBuilder: (_, i) {
                                final s = shown[i];
                                final roles = ((s['roles'] as List?) ?? const [])
                                    .map((r) => r.toString().replaceAll('_', ' '))
                                    .join(', ');
                                final locked = s['login_restricted'] == true;
                                final extra = [
                                  if (roles.isNotEmpty) roles,
                                  if ((s['class_name'] ?? '').toString().isNotEmpty) 'Class: ${s['class_name']}',
                                  if ((s['section_name'] ?? '').toString().isNotEmpty) 'Head of ${s['section_name']}',
                                ].join('\n');
                                return Card(
                                  child: ListTile(
                                    leading: PersonAvatar(photoUrl: s['photo_url'] as String?, name: '${s['name']}'),
                                    title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                    subtitle: Text(
                                      [
                                        '@${s['username']}  |  ${s['phone']}',
                                        if (extra.isNotEmpty) extra,
                                      ].join('\n'),
                                      style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                                    ),
                                    isThreeLine: true,
                                    trailing: locked ? Icon(Icons.lock, color: cs.error, size: 20) : const Icon(Icons.chevron_right),
                                    onTap: () => _open(s),
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                ]),
    );
  }
}
