import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kiosk_mode/kiosk_mode.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../screens/widgets.dart';
import 'cbt_exam_screen.dart';
import 'cbt_offline_ui.dart';

/// Where a student takes a CBT exam, before (and without) signing in:
/// registration number + the exam code the invigilator reads out, then a screen to confirm their details, then Start.
/// The first device that starts an exam keeps it. Any other device is told it has already started.
class CbtEntryScreen extends ConsumerStatefulWidget {
  const CbtEntryScreen({super.key});
  @override
  ConsumerState<CbtEntryScreen> createState() => _CbtEntryScreenState();
}

class _CbtEntryScreenState extends ConsumerState<CbtEntryScreen> {
  final _reg = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _info; // answer of cbtx/lookup, set on the confirm screen
  String _device = '';
  String _label = 'Phone';
  String? _status; // shown while we wait for the screen lock

  @override
  void initState() {
    super.initState();
    _device = _deviceId();
    _label = 'Android device ${_device.substring(0, 4).toUpperCase()}';
  }

  @override
  void dispose() {
    _reg.dispose();
    _code.dispose();
    super.dispose();
  }

  /// A random id made once and kept on this phone. A different phone (or cleared app data) is a different device.
  String _deviceId() {
    final prefs = ref.read(prefsProvider);
    var id = prefs.getString('cbt_device_id') ?? '';
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) {
      final r = Random.secure();
      id = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
      prefs.setString('cbt_device_id', id);
    }
    return id;
  }

  String get _base => ref.read(appProvider).school?.apiBase ?? '';

  Map<String, dynamic> get _body => {'reg_number': _reg.text.trim(), 'code': _code.text.trim(), 'device_id': _device, 'device_label': _label};

  Future<void> _lookup() async {
    if (_reg.text.trim().isEmpty || _code.text.trim().isEmpty) {
      setState(() => _error = 'Enter your registration number and the exam code.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(apiProvider).request('POST', _base, 'cbtx/lookup', body: _body) as Map);
      if (!mounted) return;
      setState(() {
        _info = d;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : 'Could not check your details. Try again.';
        _busy = false;
      });
    }
  }

  /// Pins the screen when the school asked for it. Android shows its own prompt the first time; we wait for the student to accept.
  Future<bool> _lockScreen() async {
    final mode = '${(_info?['exam'] as Map?)?['lock_mode'] ?? 'off'}';
    if (mode == 'off') return true;
    try {
      if (await getKioskMode() == KioskMode.enabled) return true;
      if (mounted) setState(() => _status = 'Allow screen pinning when your device asks, to start the exam.');
      await startKioskMode();
      for (var i = 0; i < 40; i++) {
        await Future.delayed(const Duration(milliseconds: 500));
        if (await getKioskMode() == KioskMode.enabled) return true;
      }
    } catch (_) {}
    await cbtReleaseLock();
    return false;
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    var locked = false;
    try {
      if (!await _lockScreen()) {
        if (!mounted) return;
        final full = '${(_info?['exam'] as Map?)?['lock_mode']}' == 'full';
        setState(() {
          _error = full
              ? 'This device is not set up for locked exams. Ask your invigilator for help.'
              : 'The exam needs screen pinning. Tap Start exam again and allow it when your device asks.';
          _busy = false;
          _status = null;
        });
        return;
      }
      locked = '${(_info?['exam'] as Map?)?['lock_mode'] ?? 'off'}' != 'off';
      final d = Map<String, dynamic>.from(await ref.read(apiProvider).request('POST', _base, 'cbtx/start', body: _body) as Map);
      if (!mounted) return;
      if (d['submitted'] == true) {
        if (locked) await cbtReleaseLock();
        setState(() {
          _info = {...?_info, 'state': 'completed', 'can_start': false, 'message': 'You have already submitted this exam.', 'result': d['result']};
          _busy = false;
        });
        return;
      }
      final exam = (_info?['exam'] as Map?) ?? const {};
      await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => CbtExamScreen(start: d, base: _base, deviceId: _device, title: '${exam['title'] ?? d['title'] ?? 'Exam'}', autoSubmit: exam['auto_submit'] != false),
      ));
    } catch (e) {
      if (locked) await cbtReleaseLock();
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : 'Could not start the exam. Check your connection and try again.';
        _busy = false;
        _status = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirm = _info != null;
    return PopScope(
      canPop: !confirm,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && confirm) setState(() => _info = null);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(confirm ? 'Confirm your details' : 'CBT exam')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(padding: const EdgeInsets.all(20), children: confirm ? _confirmView() : _formView()),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _formView() {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return [
      const SizedBox(height: 8),
      Icon(Icons.quiz_outlined, size: 56, color: cs.primary),
      const SizedBox(height: 12),
      Text('Take your exam', textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text('Enter your registration number and the exam code your invigilator gives you. You do not need to sign in.', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
      const SizedBox(height: 22),
      TextField(
        controller: _reg,
        enabled: !_busy,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.next,
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
        decoration: const InputDecoration(labelText: 'Registration number', prefixIcon: Icon(Icons.badge_outlined)),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _code,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.go,
        maxLength: 12,
        onSubmitted: (_) => _lookup(),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(labelText: 'Exam code', prefixIcon: Icon(Icons.key_outlined), counterText: ''),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        ErrorBox(_error!),
      ],
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: _busy ? null : _lookup,
        icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.arrow_forward),
        label: const Text('Continue'),
      ),
      const SizedBox(height: 24),
      const CbtOfflineSection(),
    ];
  }

  List<Widget> _confirmView() {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final info = _info!;
    final st = Map<String, dynamic>.from((info['student'] as Map?) ?? const {});
    final ex = Map<String, dynamic>.from((info['exam'] as Map?) ?? const {});
    final state = '${info['state']}';
    final can = info['can_start'] == true;
    final msg = '${info['message'] ?? ''}';
    final subs = ((ex['subjects'] as List?) ?? const []).join(', ');
    final photo = '${st['passport_url'] ?? ''}';
    final left = info['remaining_seconds'] is num ? (info['remaining_seconds'] as num).toInt() : null;
    final result = info['result'] is Map ? Map<String, dynamic>.from(info['result'] as Map) : null;
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 110, child: Text(k, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant))),
            Expanded(child: Text(v, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
          ]),
        );
    return [
      Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: photo.isEmpty
              ? Container(width: 120, height: 140, color: cs.surfaceContainerHighest, child: Icon(Icons.person, size: 64, color: cs.onSurfaceVariant))
              : Image.network(photo, width: 120, height: 140, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 120, height: 140, color: cs.surfaceContainerHighest, child: Icon(Icons.person, size: 64, color: cs.onSurfaceVariant))),
        ),
      ),
      const SizedBox(height: 14),
      Text('${st['name']}', textAlign: TextAlign.center, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      Text('${st['reg_number']}  |  ${st['class']}', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          row('Exam', '${ex['title']}'),
          if (subs.isNotEmpty) row('Subjects', subs),
          row('Questions', '${ex['questions']}'),
          row('Duration', '${ex['duration']} minutes'),
          if (state == 'ongoing' && left != null) row('Time left', '${left ~/ 60} min ${left % 60} sec'),
        ]),
      ),
      const SizedBox(height: 14),
      if (state == 'completed') ...[
        RkNote('You have already submitted this exam.', Icons.check_circle_outline, Colors.green.shade700),
        if (result != null) ...[
          const SizedBox(height: 10),
          Text('${result['correct']} out of ${result['total']}', textAlign: TextAlign.center, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
        ],
      ] else if (!can && msg.isNotEmpty)
        RkNote(msg, Icons.info_outline, cs.error)
      else ...[
        Text('Before you start', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        for (final line in [
          'Check that the name and photo above are yours. If not, tell your invigilator.',
          'The timer keeps running, even if you close the app.',
          'Your answers are saved as you pick them.',
          'The Back button does nothing during the exam. Use Submit when you are done.',
          'Leaving the app for 3 seconds or more counts as a warning. ${ex['auto_submit'] == false ? '' : 'At ${ex['max_warnings']} warnings your exam is submitted.'}',
          'This exam will only open on this device. Another device cannot continue it unless your invigilator allows it.',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.check_circle_outline, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(line, style: t.bodySmall)),
            ]),
          ),
      ],
      if (_status != null) ...[
        const SizedBox(height: 12),
        RkNote(_status!, Icons.push_pin_outlined, cs.primary),
      ],
      if (_error != null) ...[
        const SizedBox(height: 12),
        ErrorBox(_error!),
      ],
      const SizedBox(height: 16),
      if (can)
        FilledButton.icon(
          onPressed: _busy ? null : _start,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow),
          label: Text(state == 'ongoing' ? 'Continue exam' : 'Start exam'),
        ),
      const SizedBox(height: 8),
      TextButton(onPressed: _busy ? null : () => setState(() => _info = null), child: Text(can ? 'This is not me' : 'Back')),
    ];
  }
}

/// A short coloured note with an icon.
class RkNote extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;
  const RkNote(this.text, this.icon, this.color, {super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}
