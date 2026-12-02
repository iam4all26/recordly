import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Asks the server for the ID card PDF of these staff and lets the user save it. Returns an error text, or null when fine.
Future<String?> saveStaffIdCards(WidgetRef ref, List<int> ids) async {
  try {
    final d = Map<String, dynamic>.from(
        await ref.read(appProvider.notifier).authed('POST', 'staff/idcards', body: {'ids': ids}) as Map);
    final saved = await FilePicker.platform.saveFile(
      dialogTitle: 'Save ID cards',
      fileName: '${d['filename']}',
      type: FileType.custom,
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
    _snack(err ?? 'ID cards saved.');
  }

  @override
  Widget build(BuildContext context) {
    final list = _active;
    final all = list.isNotEmpty && _picked.length == list.length;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Staff ID cards')),
      body: Column(children: [
        if (_busy) const LinearProgressIndicator(minHeight: 3),
        CheckboxListTile(
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text('Select all (${list.length})'),
          value: all,
          onChanged: _busy
              ? null
              : (v) => setState(() {
                    _picked.clear();
                    if (v == true) _picked.addAll(list.take(60).map((s) => (s['id'] as num).toInt()));
                  }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('Active staff only, up to 60 cards per file.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final s = list[i];
              final id = (s['id'] as num).toInt();
              return Card(
                child: CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  secondary: PersonAvatar(photoUrl: s['photo_url'] as String?, name: '${s['name']}', radius: 20),
                  title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(((s['roles'] as List?) ?? const []).map((r) => r.toString().replaceAll('_', ' ')).join(', ')),
                  value: _picked.contains(id),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                            if (v == true) {
                              if (_picked.length >= 60) {
                                _snack('You can print up to 60 at a time.');
                              } else {
                                _picked.add(id);
                              }
                            } else {
                              _picked.remove(id);
                            }
                          }),
                ),
              );
            },
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: (_busy || _picked.isEmpty) ? null : _go,
                icon: const Icon(Icons.badge_outlined),
                label: Text(_busy ? 'Preparing...' : 'Make ID cards (${_picked.length})'),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
