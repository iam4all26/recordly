import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Pick a class, tick students and save their ID cards as one PDF (up to 80).
class StudentIdCardsScreen extends ConsumerStatefulWidget {
  const StudentIdCardsScreen({super.key});

  @override
  ConsumerState<StudentIdCardsScreen> createState() => _StudentIdCardsScreenState();
}

class _StudentIdCardsScreenState extends ConsumerState<StudentIdCardsScreen> {
  List<Map<String, dynamic>> _classes = [], _students = [];
  final Set<int> _picked = {};
  int? _classId;
  bool _loading = true, _busy = false;
  String? _error;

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
      _picked.clear();
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'id-cards/students', query: {if (_classId != null) 'class_id': _classId}) as Map);
      _classes = _maps(d['classes']);
      _students = _maps(d['students']);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _go() async {
    setState(() => _busy = true);
    String? err;
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', 'id-cards/students', body: {'ids': _picked.toList()}) as Map);
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: 'Save ID cards',
        fileName: '${d['filename']}',
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The ID cards could not be saved.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(err ?? 'ID cards saved.');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final all = _students.isNotEmpty && _picked.length == (_students.length > 80 ? 80 : _students.length);
    return Scaffold(
      appBar: AppBar(title: const Text('Student ID cards')),
      body: Column(children: [
        if (_busy || _loading) const LinearProgressIndicator(minHeight: 3),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: PickField<int>(
            value: _classId,
            decoration: const InputDecoration(labelText: 'Class'),
            items: [for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
            onChanged: (v) {
              _classId = v;
              _load();
            },
          ),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)),
        if (_classId == null && _classes.isNotEmpty)
          const Padding(padding: EdgeInsets.all(24), child: Text('Choose a class to see its students.'))
        else if (!_loading && _students.isEmpty && _classId != null)
          const Padding(padding: EdgeInsets.all(24), child: Text('No active students in this class.'))
        else ...[
          CheckboxListTile(
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text('Select all (${_students.length})'),
            value: all,
            onChanged: _busy
                ? null
                : (v) => setState(() {
                      _picked.clear();
                      if (v == true) _picked.addAll(_students.take(80).map((s) => (s['id'] as num).toInt()));
                    }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Active students only, up to 80 cards per file.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ),
          ),
        ],
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            itemCount: _students.length,
            itemBuilder: (_, i) {
              final s = _students[i];
              final id = (s['id'] as num).toInt();
              return Card(
                child: CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  secondary: PersonAvatar(photoUrl: s['photo_url'] as String?, name: '${s['name']}', radius: 20),
                  title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${s['reg_number'] ?? ''}'),
                  value: _picked.contains(id),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                            if (v == true) {
                              if (_picked.length >= 80) {
                                _snack('You can print up to 80 at a time.');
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
