import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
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
      final saved = await saveDownload(
        dialogTitle: 'Save ID cards',
        fileName: '${d['filename']}',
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
    if (err != null) _snack(err);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final all = _students.isNotEmpty && _picked.length == (_students.length > 80 ? 80 : _students.length);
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
                const Expanded(child: Text('Student ID Cards', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.badge_outlined, color: Colors.white),
                ),
              ]),
            ),
          ),
        ),
        if (_busy || _loading) const LinearProgressIndicator(minHeight: 3),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: PickCard<int>(
            value: _classId,
            label: 'Class',
            icon: Icons.groups_outlined,
            hint: 'Choose a class',
            items: [for (final c in _classes) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
            onChanged: (v) {
              _classId = v;
              _load();
            },
          ),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!)),
        if (_classId == null && _classes.isNotEmpty)
          Padding(padding: const EdgeInsets.all(24), child: Text('Choose a class to see its students.', style: TextStyle(color: cs.onSurfaceVariant)))
        else if (!_loading && _students.isEmpty && _classId != null)
          Padding(padding: const EdgeInsets.all(24), child: Text('No active students in this class.', style: TextStyle(color: cs.onSurfaceVariant)))
        else if (_students.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Row(children: [
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _busy
                    ? null
                    : () => setState(() {
                          final was = all;
                          _picked.clear();
                          if (!was) _picked.addAll(_students.take(80).map((s) => (s['id'] as num).toInt()));
                        }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(all ? Icons.check_box : Icons.check_box_outline_blank, color: cs.primary),
                    const SizedBox(width: 8),
                    Text('Select all (${_students.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
              const Spacer(),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
                  child: Text('Active students only · Up to 80 per file', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                ),
              ),
            ]),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            itemCount: _students.length,
            itemBuilder: (_, i) {
              final s = _students[i];
              final id = (s['id'] as num).toInt();
              final on = _picked.contains(id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: _busy
                      ? null
                      : () => setState(() {
                            if (!on) {
                              if (_picked.length >= 80) {
                                _snack('You can print up to 80 at a time.');
                              } else {
                                _picked.add(id);
                              }
                            } else {
                              _picked.remove(id);
                            }
                          }),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: on ? cs.primary.withValues(alpha: 0.06) : cs.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: on ? cs.primary.withValues(alpha: 0.5) : cs.outlineVariant.withValues(alpha: 0.6)),
                    ),
                    child: Row(children: [
                      Checkbox(value: on, onChanged: null),
                      PersonAvatar(photoUrl: s['photo_url'] as String?, name: '${s['name']}', radius: 21),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text('${s['reg_number'] ?? ''}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                        ]),
                      ),
                    ]),
                  ),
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
