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

  Future<bool> _confirm(String title, String text, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _act(Map<String, dynamic> s, String path, Map<String, dynamic> body) async {
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', path, body: {'id': s['id'], ...body}) as Map);
      _snack(d['message']?.toString() ?? 'Done.');
      _load();
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not complete. Check your connection.');
    }
  }

  Future<void> _menu(String v, Map<String, dynamic> s) async {
    final isActive = s['status'] == 'active';
    final locked = s['login_restricted'] == true;
    if (v == 'edit' || v == 'reset') {
      _open(s);
    } else if (v == 'lock') {
      if (await _confirm(locked ? 'Unlock login?' : 'Lock login?', locked ? '${s['name']} will be able to sign in again.' : '${s['name']} will be blocked from signing in.', locked ? 'Unlock' : 'Lock')) {
        _act(s, 'staff/status', {'restricted': !locked});
      }
    } else if (v == 'status') {
      if (await _confirm(isActive ? 'Disable this staff member?' : 'Enable this staff member?',
          isActive ? 'They will not be able to sign in until you enable them again.' : '${s['name']} will be able to sign in again.', isActive ? 'Disable' : 'Enable')) {
        _act(s, 'staff/status', {'status': isActive ? 'disabled' : 'active'});
      }
    } else if (v == 'delete') {
      if (await _confirm('Delete permanently?', '${s['name']} will be removed from the system. This cannot be undone.', 'Delete')) {
        _act(s, 'staff/delete', {});
      }
    }
  }

  String _roleFilter = '';

  List<String> get _allRoles {
    final set = <String>{};
    for (final s in _staff) {
      for (final r in ((s['roles'] as List?) ?? const [])) {
        set.add(r.toString());
      }
    }
    return set.toList()..sort();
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
                Text('Staff', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Manage school staff accounts', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            if (!_loading && _error == null)
              Material(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StaffIdCardsScreen(staff: _staff))),
                  child: const Tooltip(message: 'ID cards', child: SizedBox(width: 46, height: 46, child: Icon(Icons.badge_outlined, color: Colors.white))),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _info(BuildContext context, IconData icon, String text) {
    final cs = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: cs.primary),
      const SizedBox(width: 4),
      Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
    ]);
  }

  Widget _card(BuildContext context, Map<String, dynamic> s) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final isActive = s['status'] == 'active';
    final locked = s['login_restricted'] == true;
    final roles = ((s['roles'] as List?) ?? const []).map((r) => r.toString().replaceAll('_', ' ')).map((r) => r.isEmpty ? r : r[0].toUpperCase() + r.substring(1)).join(', ');
    final cls = (s['class_name'] ?? '').toString();
    final sec = (s['section_name'] ?? '').toString();
    final tone = isActive ? Colors.green.shade700 : Colors.red.shade600;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(s),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 2, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PersonAvatar(photoUrl: s['photo_url'] as String?, name: '${s['name']}', radius: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16))),
                  if (locked) ...[const SizedBox(width: 6), Icon(Icons.lock, color: cs.error, size: 15)],
                ]),
                const SizedBox(height: 2),
                Text('@${s['username']}  ·  ${s['phone']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                const SizedBox(height: 6),
                Wrap(spacing: 14, runSpacing: 4, children: [
                  if (roles.isNotEmpty) _info(context, Icons.work_outline, roles),
                  if (cls.isNotEmpty) _info(context, Icons.layers_outlined, cls),
                  if (sec.isNotEmpty) _info(context, Icons.account_tree_outlined, 'Head of $sec'),
                ]),
              ]),
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Text(isActive ? 'Active' : 'Disabled', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: tone)),
              ),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              onSelected: (v) => _menu(v, s),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.edit_outlined), title: Text('Edit staff'))),
                const PopupMenuItem(value: 'reset', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.key_outlined), title: Text('Reset password'))),
                PopupMenuItem(value: 'lock', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(locked ? Icons.lock_open : Icons.lock_outline), title: Text(locked ? 'Unlock login' : 'Lock login'))),
                PopupMenuItem(value: 'status', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(isActive ? Icons.block : Icons.check_circle_outline), title: Text(isActive ? 'Mark as disabled' : 'Enable staff'))),
                if (!isActive)
                  PopupMenuItem(value: 'delete', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.delete_outline, color: Colors.red.shade600), title: Text('Delete', style: TextStyle(color: Colors.red.shade600)))),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, String label, bool on, VoidCallback tap) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? cs.primary : Colors.transparent, borderRadius: BorderRadius.circular(14)),
          child: Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: on ? cs.onPrimary : cs.onSurface)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = _staff.where((s) => s['status'] == 'active').toList();
    final disabled = _staff.where((s) => s['status'] != 'active').toList();
    final q = _q.toLowerCase();
    final shown = (_showDisabled ? disabled : active).where((s) {
      if (_roleFilter.isNotEmpty && !((s['roles'] as List?) ?? const []).map((e) => e.toString()).contains(_roleFilter)) return false;
      if (q.isEmpty) return true;
      return '${s['name']} ${s['username']} ${s['phone']} ${s['email']}'.toLowerCase().contains(q);
    }).toList();
    return Scaffold(
      floatingActionButton: (_loading || _error != null)
          ? null
          : FloatingActionButton.extended(onPressed: () => _open(), icon: const Icon(Icons.person_add_alt_1), label: const Text('Add staff')),
      body: Column(children: [
        _header(context),
        if (_loading)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_error != null)
          Expanded(child: Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)))
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _q = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search name, username or phone...',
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
              const SizedBox(width: 10),
              PopupMenuButton<String>(
                tooltip: 'Filter by role',
                onSelected: (v) => setState(() => _roleFilter = v),
                itemBuilder: (_) => [
                  CheckedPopupMenuItem(value: '', checked: _roleFilter.isEmpty, child: const Text('All roles')),
                  for (final r in _allRoles) CheckedPopupMenuItem(value: r, checked: _roleFilter == r, child: Text(r.replaceAll('_', ' '))),
                ],
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: _roleFilter.isEmpty ? cs.surface : cs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  child: Icon(Icons.filter_alt_outlined, color: cs.primary),
                ),
              ),
            ]),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
            child: Row(children: [
              _tab(context, 'Active (${active.length})', !_showDisabled, () => setState(() => _showDisabled = false)),
              _tab(context, 'Disabled (${disabled.length})', _showDisabled, () => setState(() => _showDisabled = true)),
            ]),
          ),
          Expanded(
            child: SwipeTabs(index: _showDisabled ? 1 : 0, count: 2, onChanged: (i) => setState(() => _showDisabled = i == 1), child: RefreshIndicator(
              onRefresh: _load,
              child: shown.isEmpty
                  ? ListView(children: const [Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No staff found.')))])
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 2, 14, 96),
                      itemCount: shown.length,
                      itemBuilder: (_, i) => _card(context, shown[i]),
                    ),
            )),
          ),
        ],
      ]),
    );
  }
}
