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

  Widget _hdrChip(String text, {Color? color}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: (color ?? Colors.white).withValues(alpha: color == null ? 0.20 : 1), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color == null ? Colors.white : Colors.white)),
      );

  Widget _tile(IconData icon, VoidCallback? onTap) => Material(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, color: Colors.white)),
        ),
      );

  Widget _header(String status) {
    final cs = Theme.of(context).colorScheme;
    final sName = '${_s['name'] ?? widget.name}';
    final cls = '${_s['class_name'] ?? ''}';
    final reg = '${_s['reg_number'] ?? ''}';
    return CurvedHeader(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 26),
      curve: 24,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(children: [
            Row(children: [
              _tile(Icons.arrow_back, () => Navigator.of(context).maybePop()),
              const SizedBox(width: 14),
              const Expanded(
                child: Text('Student profile', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              ),
              if (!_loading && _error == null) _tile(Icons.edit_outlined, () => Navigator.pop(context, 'edit')),
              const SizedBox(width: 8),
            ]),
            if (!_loading && _error == null) ...[
              const SizedBox(height: 16),
              Stack(children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: PersonAvatar(photoUrl: _s['photo_url'] as String?, name: sName, radius: 46),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Material(
                    color: cs.primary,
                    shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 2)),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _busy ? null : _photo,
                      child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.photo_camera, size: 18, color: cs.onPrimary)),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Text(sName, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.center, children: [
                if (cls.isNotEmpty) _hdrChip(cls),
                if (reg.isNotEmpty) _hdrChip(reg),
                _hdrChip(status.isEmpty ? 'Active' : status[0].toUpperCase() + status.substring(1), color: status == 'active' ? Colors.green.shade600 : Colors.orange.shade700),
              ]),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _card(List<Widget> children, {EdgeInsets padding = const EdgeInsets.all(16)}) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: padding,
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _fact(IconData icon, String label, String value) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 18, color: cs.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
            const SizedBox(height: 1),
            Text(value.isEmpty || value == 'null' ? '-' : value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final status = (_s['status'] ?? 'active').toString();
    final canToggle = status == 'active' || status == 'inactive';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed ? 'changed' : null);
      },
      child: Scaffold(
        body: Column(children: [
          _header(status),
          if (_busy) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                          children: [
                            _card([
                              _fact(Icons.tag, 'Reg. number', '${_s['reg_number']}'),
                              _fact(Icons.school_outlined, 'Class', '${_s['class_name']}'),
                              _fact(Icons.wc, 'Gender', '${_s['gender']}'),
                              _fact(Icons.cake_outlined, 'Date of birth', '${_s['dob']}'),
                              _fact(Icons.phone_outlined, 'Contact', '${_s['contact']}'),
                              _fact(Icons.home_outlined, 'Address', '${_s['address']}'),
                              _fact(Icons.workspace_premium_outlined, 'Type', '${_s['student_type']}' == 'scholarship' ? 'Scholarship' : 'Regular'),
                            ]),
                            if (canToggle)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(minimumSize: const Size(96, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                                  onPressed: _busy ? null : _toggle,
                                  icon: Icon(status == 'active' ? Icons.block : Icons.check_circle_outline),
                                  label: Text(status == 'active' ? 'Deactivate student' : 'Reactivate student'),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(top: 6, bottom: 10),
                              child: Text('Payment history', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: cs.onSurface)),
                            ),
                            if (_payments.isNotEmpty)
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(22)),
                                child: Row(children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(14)),
                                    child: Icon(Icons.payments_outlined, color: cs.onPrimary),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('Total paid', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                                      Text(_naira(_total), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: cs.primary)),
                                    ]),
                                  ),
                                  Text('${_payments.length} payment${_payments.length == 1 ? '' : 's'}', style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
                                ]),
                              ),
                            if (_payments.isEmpty)
                              _card([
                                Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('No payment history found for this student.', style: TextStyle(color: cs.onSurfaceVariant)))),
                              ])
                            else
                              for (final p in _payments)
                                _card(padding: const EdgeInsets.all(14), [
                                  Row(children: [
                                    Expanded(child: Text(_naira((p['amount'] as num?) ?? 0), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                                    Text('${p['date']}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                                  ]),
                                  const SizedBox(height: 4),
                                  Text('${p['type']}  |  ${p['term']} (${p['session']})', style: const TextStyle(fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(20)),
                                    child: Text('Receipt #${p['receipt']}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
                                  ),
                                ]),
                          ],
                        ),
                      ),
          ),
        ]),
      ),
    );
  }
}
