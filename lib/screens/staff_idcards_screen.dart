import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Asks the server for the ID card PDF of these staff and lets the user save it. Returns an error text, or null when fine.
Future<String?> saveStaffIdCards(WidgetRef ref, List<int> ids) async {
  try {
    final d = Map<String, dynamic>.from(
        await ref.read(appProvider.notifier).authed('POST', 'staff/idcards', body: {'ids': ids}) as Map);
    final saved = await saveDownload(
      dialogTitle: 'Save ID cards',
      fileName: '${d['filename']}',
      allowedExtensions: const ['pdf'],
      bytes: base64Decode('${d['pdf']}'),
    );
    return saved == null ? 'Not saved.' : null;
  } on ApiException catch (e) {
    return e.message;
  } catch (_) {
    return 'The ID cards could not be saved.';
  }
}

/// Pick active staff and print their ID cards as one PDF (up to 60).
class StaffIdCardsScreen extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> staff;
  const StaffIdCardsScreen({super.key, required this.staff});

  @override
  ConsumerState<StaffIdCardsScreen> createState() => _StaffIdCardsScreenState();
}

class _StaffIdCardsScreenState extends ConsumerState<StaffIdCardsScreen> {
  final Set<int> _picked = {};
  bool _busy = false;

  List<Map<String, dynamic>> get _active => widget.staff.where((s) => s['status'] == 'active').toList();

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _go() async {
    setState(() => _busy = true);
    final err = await saveStaffIdCards(ref, _picked.toList());
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) _snack(err);
  }

  final _search = TextEditingController();
  String _q = '';
  String _role = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<String> _rolesOf(Map<String, dynamic> s) => ((s['roles'] as List?) ?? const []).map((r) => r.toString()).toList();

  List<Map<String, dynamic>> get _shown {
    final q = _q.toLowerCase();
    return _active.where((s) {
      if (_role.isNotEmpty && !_rolesOf(s).contains(_role)) return false;
      if (q.isEmpty) return true;
      return '${s['name']} ${s['username']} ${s['phone']}'.toLowerCase().contains(q);
    }).toList();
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
                Text('Staff ID Cards', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Generate ID cards for staff', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.badge_outlined, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _shown;
    final all = list.isNotEmpty && list.every((s) => _picked.contains((s['id'] as num).toInt()));
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final roles = <String>{for (final s in _active) ..._rolesOf(s)}.toList()..sort();
    return Scaffold(
      body: Column(children: [
        _header(context),
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 8), children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                ColorTile(Icons.badge_outlined, color: cs.primary, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Create Staff ID Cards', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('Select staff members and generate printable ID cards.', style: t.bodySmall),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _q = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search staff...',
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
                onSelected: (v) => setState(() => _role = v),
                itemBuilder: (_) => [
                  CheckedPopupMenuItem(value: '', checked: _role.isEmpty, child: const Text('All roles')),
                  for (final r in roles) CheckedPopupMenuItem(value: r, checked: _role == r, child: Text(r.replaceAll('_', ' '))),
                ],
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: _role.isEmpty ? cs.surface : cs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  child: Icon(Icons.filter_alt_outlined, color: cs.primary),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Text('Active staff only, up to 60 cards per file.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 6),
            Row(children: [
              Checkbox(
                value: all,
                onChanged: _busy
                    ? null
                    : (v) => setState(() {
                          for (final s in list) {
                            _picked.remove((s['id'] as num).toInt());
                          }
                          if (v == true) _picked.addAll(list.take(60).map((s) => (s['id'] as num).toInt()));
                        }),
              ),
              Expanded(child: Text('Select all (${list.length})', style: const TextStyle(fontWeight: FontWeight.w800))),
              Text('${_picked.length} selected', style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
            if (list.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No staff found.'))),
            for (final s in list)
              Builder(builder: (context) {
                final id = (s['id'] as num).toInt();
                final on = _picked.contains(id);
                void toggle(bool? v) => setState(() {
                      if (v == true) {
                        if (_picked.length >= 60) {
                          _snack('You can print up to 60 at a time.');
                        } else {
                          _picked.add(id);
                        }
                      } else {
                        _picked.remove(id);
                      }
                    });
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: on ? cs.primary.withValues(alpha: 0.6) : cs.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: _busy ? null : () => toggle(!on),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
                      child: Row(children: [
                        Checkbox(value: on, onChanged: _busy ? null : toggle),
                        PersonAvatar(photoUrl: s['photo_url'] as String?, name: '${s['name']}', radius: 21),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            Text(
                              _rolesOf(s).map((r) => r.replaceAll('_', ' ')).map((r) => r.isEmpty ? r : r[0].toUpperCase() + r.substring(1)).join(', '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodySmall,
                            ),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                );
              }),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: (_busy || _picked.isEmpty) ? null : _go,
                icon: const Icon(Icons.print_outlined),
                label: Text(_busy ? 'Preparing...' : 'Make ID Cards (${_picked.length})'),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
