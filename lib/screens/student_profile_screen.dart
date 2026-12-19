import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

String _naira(num v) {
  final s = v.toStringAsFixed(2);
  final parts = s.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return 'N$whole.${parts[1]}';
}

/// One student: details, photo, status and payment history. Admin and ICT officer.
/// Pops with 'edit' when the user taps Edit, and with 'changed' when something was saved.
class StudentProfileScreen extends ConsumerStatefulWidget {
  final int studentId;
  final String name;
  const StudentProfileScreen({super.key, required this.studentId, required this.name});

  @override
  ConsumerState<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends ConsumerState<StudentProfileScreen> {
  bool _loading = true;
  bool _busy = false;
  bool _changed = false;
  String? _error;
  Map<String, dynamic> _s = {};
  List<Map<String, dynamic>> _payments = [];
  num _total = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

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
      final d = Map<String, dynamic>.from(await ref
          .read(appProvider.notifier)
          .authed('GET', 'students/profile', query: {'id': widget.studentId}) as Map);
      _s = Map<String, dynamic>.from(d['student'] as Map);
      _payments = ((d['payments'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _total = (d['payments_total'] as num?) ?? 0;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _photo() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) {
      _snack('That picture could not be read. Try another one.');
      return;
    }
    if (bytes.length >= 2000000) {
      _snack('The picture is too large. Choose one under 2 MB.');
      return;
    }
    setState(() => _busy = true);
    try {
      final d = await ref.read(appProvider.notifier).authedUpload('students/photo',
          fileField: 'file', bytes: bytes, filename: f.name, fields: {'id': '${widget.studentId}'});
      if (!mounted) return;
      ref.invalidate(photoBookProvider); // lists pick up the new picture
      setState(() {
        _s['photo_url'] = (d as Map)['photo_url'];
        _busy = false;
        _changed = true;
      });
      _snack('Photo updated.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    }
  }

  Future<void> _toggle() async {
    final active = _s['status'] == 'active';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(active ? 'Deactivate student?' : 'Reactivate student?'),
        content: Text(active
            ? 'They may lose access to services until you reactivate them.'
            : 'The student will be active again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(active ? 'Deactivate' : 'Reactivate')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await ref
          .read(appProvider.notifier)
          .authed('POST', 'students/status', body: {'id': widget.studentId, 'status': active ? 'inactive' : 'active'}) as Map);
      if (!mounted) return;
      setState(() {
        _s['status'] = d['status'];
        _busy = false;
        _changed = true;
      });
      _snack(d['message']?.toString() ?? 'Saved.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    }
  }

  Widget _fact(String label, String value) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 110, child: Text(label, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant))),
        Expanded(child: Text(value.isEmpty ? '-' : value, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final status = (_s['status'] ?? 'active').toString();
    final canToggle = status == 'active' || status == 'inactive';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed ? 'changed' : null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Student profile'),
          actions: [
            if (!_loading && _error == null)
              IconButton(
                tooltip: 'Edit details',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.pop(context, 'edit'),
              ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      children: [
                        if (_busy) const LinearProgressIndicator(minHeight: 3),
                        const SizedBox(height: 8),
                        Center(
                          child: Stack(children: [
                            PersonAvatar(photoUrl: _s['photo_url'] as String?, name: '${_s['name']}', radius: 54),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Material(
                                color: cs.primary,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: _busy ? null : _photo,
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Icon(Icons.photo_camera, size: 18, color: cs.onPrimary),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        Center(child: Text('${_s['name']}', textAlign: TextAlign.center, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                        const SizedBox(height: 6),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: (status == 'active' ? Colors.green : Colors.orange).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              status.isEmpty ? 'Active' : status[0].toUpperCase() + status.substring(1),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: status == 'active' ? Colors.green.shade800 : Colors.orange.shade900,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            child: Column(children: [
                              _fact('Reg. number', '${_s['reg_number']}'),
                              _fact('Class', '${_s['class_name']}'),
                              _fact('Gender', '${_s['gender']}'),
                              _fact('Date of birth', '${_s['dob']}'),
                              _fact('Contact', '${_s['contact']}'),
                              _fact('Address', '${_s['address']}'),
                              _fact('Type', '${_s['student_type']}' == 'scholarship' ? 'Scholarship' : 'Regular'),
                            ]),
                          ),
                        ),
                        if (canToggle) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44)),
                            onPressed: _busy ? null : _toggle,
                            icon: Icon(status == 'active' ? Icons.block : Icons.check_circle_outline),
                            label: Text(status == 'active' ? 'Deactivate student' : 'Reactivate student'),
                          ),
                        ],
                        const SizedBox(height: 20),
                        Row(children: [
                          Expanded(child: Text('Payment history', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                          if (_payments.isNotEmpty)
                            Text('Total ${_naira(_total)}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 6),
                        if (_payments.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text('No payment history found for this student.', style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                          )
                        else
                          for (final p in _payments)
                            Card(
                              child: ListTile(
                                title: Text(_naira((p['amount'] as num?) ?? 0), style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: Text('${p['type']} - ${p['term']} (${p['session']})\nReceipt #${p['receipt']}'),
                                isThreeLine: true,
                                trailing: Text('${p['date']}', style: t.bodySmall),
                              ),
                            ),
                      ],
                    ),
                  ),
      ),
    );
  }
}
