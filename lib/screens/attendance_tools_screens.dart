import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

/// Gate scanner: a school phone scans staff ID cards (the card QR holds the staff id) and records the sign in or sign out.
class GateScannerScreen extends ConsumerStatefulWidget {
  const GateScannerScreen({super.key});

  @override
  ConsumerState<GateScannerScreen> createState() => _GateScannerScreenState();
}

class _GateScannerScreenState extends ConsumerState<GateScannerScreen> {
  final MobileScannerController _cam = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  String _action = 'sign_in';
  bool _busy = false;
  bool _ok = true;
  String? _message;
  String? _lastCode;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _cam.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy || capture.barcodes.isEmpty) return;
    final code = (capture.barcodes.first.rawValue ?? '').trim();
    if (code.isEmpty) return;
    // the same card held in front of the camera is not recorded twice within a few seconds
    if (code == _lastCode && DateTime.now().difference(_lastAt).inSeconds < 5) return;
    _lastCode = code;
    _lastAt = DateTime.now();
    setState(() => _busy = true);
    try {
      final r = await ref.read(appProvider.notifier).authed('POST', 'staff-attendance/scan', body: {'staff_id': code, 'action': _action});
      _ok = true;
      _message = (r is Map && r['message'] != null) ? r['message'].toString() : 'Recorded.';
    } on ApiException catch (e) {
      _ok = false;
      _message = e.message;
    } catch (_) {
      _ok = false;
      _message = 'Could not reach the server. Check the connection and scan again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        RkHeader('Gate scanner', subtitle: 'Scan staff ID cards to sign in or out', trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.qr_code_scanner, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            )),
        Expanded(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'sign_in', label: Text('Sign in'), icon: Icon(Icons.login)),
              ButtonSegment(value: 'sign_out', label: Text('Sign out'), icon: Icon(Icons.logout)),
            ],
            selected: {_action},
            onSelectionChanged: (s) => setState(() => _action = s.first),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: MobileScanner(
                controller: _cam,
                onDetect: _onDetect,
                errorBuilder: (context, error, child) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('The camera could not start. Allow camera access for Recordly in your phone settings and open this screen again.',
                        textAlign: TextAlign.center, style: TextStyle(color: cs.error)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_busy) const LinearProgressIndicator(),
          if (_message != null && !_busy)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (_ok ? Colors.green : cs.error).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                Icon(_ok ? Icons.check_circle : Icons.error, color: _ok ? Colors.green : cs.error),
                const SizedBox(width: 10),
                Expanded(child: Text(_message!, style: const TextStyle(fontWeight: FontWeight.w700))),
              ]),
            )
          else if (!_busy)
            Text('Hold a staff ID card in front of the camera.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
        ]),
      ),
        ),
      ]),
    );
  }
}

/// The admin picks what happens when a staff member signs in outside the school.
class AttendanceRuleScreen extends ConsumerStatefulWidget {
  const AttendanceRuleScreen({super.key});

  @override
  ConsumerState<AttendanceRuleScreen> createState() => _AttendanceRuleScreenState();
}

class _AttendanceRuleScreenState extends ConsumerState<AttendanceRuleScreen> {
  String _enforce = 'block';
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _saved;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'staff-attendance/config');
      if (d is Map && d['enforce'] == 'flag') _enforce = 'flag';
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load the current rule.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _saved = null;
    });
    try {
      final r = await ref.read(appProvider.notifier).authed('POST', 'staff-attendance/rule', body: {'enforce': _enforce});
      _saved = (r is Map && r['message'] != null) ? r['message'].toString() : 'Saved.';
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Please try again.';
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _option(String value, String title, String subtitle) {
    final selected = _enforce == value;
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: selected ? cs.primary.withValues(alpha: 0.07) : cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: selected ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6), width: selected ? 2 : 1),
      ),
      child: ListTile(
        onTap: () => setState(() => _enforce = value),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked, color: selected ? cs.primary : null),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(children: [
        RkHeader('Attendance rule', subtitle: 'What happens when staff sign in off-site', trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.location_on_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            )),
        Expanded(
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text('When a staff member signs in and the phone says they are outside the school. Signing out never needs a location.',
                  style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 12),
              _option('block', 'Block when outside', 'The sign in is refused. Best when GPS is reliable at your school.'),
              _option('flag', 'Flag for review', 'The sign in is saved and marked for review. Best when GPS is weak indoors.'),
              const SizedBox(height: 12),
              if (_error != null) ErrorBox(_error!),
              if (_saved != null)
                Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_saved!, style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w700))),
              FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving...' : 'Save')),
            ]),
        ),
      ]),
    );
  }
}
