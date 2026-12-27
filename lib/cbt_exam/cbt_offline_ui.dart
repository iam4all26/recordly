import 'dart:async';
import 'dart:math';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kiosk_mode/kiosk_mode.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../screens/widgets.dart';
import 'cbt_exam_screen.dart';
import 'cbt_offline_core.dart';

/// This phone's exam device id (the same one the online exam uses) and a short name for it.
({String id, String label}) cbtDeviceInfo(WidgetRef ref) {
  final prefs = ref.read(prefsProvider);
  var id = prefs.getString('cbt_device_id') ?? '';
  if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) {
    final r = Random.secure();
    id = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
    prefs.setString('cbt_device_id', id);
  }
  return (id: id, label: 'Android device ${id.substring(0, 4).toUpperCase()}');
}

String _whenEpoch(dynamic e) {
  if (e is! num) return '-';
  final d = DateTime.fromMillisecondsSinceEpoch(e.toInt() * 1000);
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${d.day} ${m[d.month - 1]} ${d.year}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

DateTime? _parseSchoolTime(dynamic s) => s == null ? null : DateTime.tryParse('$s'.replaceFirst(' ', 'T'));

class _Note extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;
  const _Note(this.text, this.icon, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700))),
        ]),
      );
}

/// The exam packs unlocked in this app session (the exam code is typed once per device after the app starts).
class CbtUnlocked {
  static final Map<int, Map<String, dynamic>> _secure = {};
  static final Map<int, String> _code = {};
  static final Map<int, String> _version = {};
  static Map<String, dynamic>? secure(int examId, String version) => _version[examId] == version ? _secure[examId] : null;
  static String code(int examId) => _code[examId] ?? '';
  static void put(int examId, String version, String code, Map<String, dynamic> secure) {
    _secure[examId] = secure;
    _code[examId] = code;
    _version[examId] = version;
  }
}

// =====================================================================================================
// Student side
// =====================================================================================================

/// On the exam entry screen: the exams saved on this device (usable with no internet) and the finished exams waiting to be sent.
class CbtOfflineSection extends ConsumerStatefulWidget {
  const CbtOfflineSection({super.key});
  @override
  ConsumerState<CbtOfflineSection> createState() => _CbtOfflineSectionState();
}

class _CbtOfflineSectionState extends ConsumerState<CbtOfflineSection> {
  List<Map<String, dynamic>> _packs = [];
  int _waiting = 0;
  bool _sending = false;
  String? _error;
  Timer? _timer;

  String get _base => ref.read(appProvider).school?.apiBase ?? '';

  @override
  void initState() {
    super.initState();
    _load();
    _sync(silent: true);
    _timer = Timer.periodic(const Duration(seconds: 40), (_) => _sync(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await CbtOfflineStore.instance.listPacks(_base);
    final w = (await CbtOfflineStore.instance.listOutbox(_base)).length;
    if (mounted) setState(() {
      _packs = p;
      _waiting = w;
    });
  }

  Future<void> _sync({bool silent = false}) async {
    if (_sending || _base.isEmpty) return;
    if (!silent) setState(() => _sending = true);
    final r = await cbtOfflineSync(ref.read(apiProvider), _base);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _waiting = r.waiting;
      _error = r.error;
    });
    if (!silent) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.waiting == 0 ? 'All saved exams have been sent.' : 'Not sent yet. Connect to the internet and try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_packs.isEmpty && _waiting == 0) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(height: 32),
      if (_packs.isNotEmpty) ...[
        Text('Exams on this device (no internet needed)', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (final p in _packs)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(Icons.offline_pin_outlined, color: cs.primary),
              title: Text('${(p['exam'] as Map)['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${(p['exam'] as Map)['class']}  |  ${(p['exam'] as Map)['question_count']} questions  |  ${(p['exam'] as Map)['student_count']} students'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CbtOfflineStartScreen(pack: p)));
                _load();
              },
            ),
          ),
      ],
      if (_waiting > 0) ...[
        const SizedBox(height: 8),
        _Note('$_waiting finished exam${_waiting == 1 ? '' : 's'} waiting to be sent. Keep the app and connect to the internet.', Icons.cloud_upload_outlined, Colors.orange.shade800),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: cs.error, fontSize: 12.5))),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _sending ? null : () => _sync(),
          icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.cloud_upload_outlined),
          label: const Text('Send now'),
        ),
      ],
    ]);
  }
}

/// Exam code (typed once by the invigilator), registration number, confirm, start. All of it works with no internet.
class CbtOfflineStartScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> pack;
  const CbtOfflineStartScreen({super.key, required this.pack});
  @override
  ConsumerState<CbtOfflineStartScreen> createState() => _CbtOfflineStartState();
}

class _CbtOfflineStartState extends ConsumerState<CbtOfflineStartScreen> {
  final _code = TextEditingController();
  final _reg = TextEditingController();
  Map<String, dynamic>? _secure;
  Map<String, dynamic>? _stu;
  String _enteredCode = '';
  String? _error;
  String? _status;
  bool _busy = false;
  bool _already = false; // this student already finished on this device (waiting to send)
  bool _resume = false;

  Map<String, dynamic> get _exam => Map<String, dynamic>.from(widget.pack['exam'] as Map);
  int get _examId => (_exam['exam_id'] as num).toInt();
  String get _version => '${widget.pack['pack_version']}';
  String get _base => ref.read(appProvider).school?.apiBase ?? '';

  @override
  void initState() {
    super.initState();
    final s = CbtUnlocked.secure(_examId, _version);
    if (s != null) {
      _secure = s;
      _enteredCode = CbtUnlocked.code(_examId);
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _reg.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final c = _code.text.trim();
    if (c.isEmpty) {
      setState(() => _error = 'Enter the exam code.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Unlocking...';
    });
    final s = await cbtUnlockPack(Map<String, dynamic>.from(widget.pack['secure'] as Map), c);
    if (!mounted) return;
    if (s == null) {
      setState(() {
        _busy = false;
        _status = null;
        _error = 'Wrong exam code, or the pack is damaged. Check the code and try again.';
      });
      return;
    }
    CbtUnlocked.put(_examId, _version, c, s);
    setState(() {
      _secure = s;
      _enteredCode = c;
      _busy = false;
      _status = null;
    });
  }

  Future<void> _find() async {
    final reg = _reg.text.trim().toUpperCase();
    if (reg.isEmpty) {
      setState(() => _error = 'Enter your registration number.');
      return;
    }
    FocusScope.of(context).unfocus();
    Map<String, dynamic>? hit;
    for (final s in (_secure!['students'] as List)) {
      if ('${(s as Map)['reg']}'.toUpperCase() == reg) hit = Map<String, dynamic>.from(s);
    }
    if (hit == null) {
      setState(() => _error = 'This registration number is not on this exam\'s class list.');
      return;
    }
    final sid = (hit['id'] as num).toInt();
    final store = CbtOfflineStore.instance;
    final out = await store.hasOutbox(_base, _examId, sid);
    final run = await store.loadRun(_base, _examId, sid);
    if (!mounted) return;
    setState(() {
      _stu = hit;
      _error = null;
      _already = out;
      _resume = run != null;
    });
  }

  String _windowMessage() {
    final s = _parseSchoolTime(_exam['start_date']);
    final e = _parseSchoolTime(_exam['end_date']);
    final now = DateTime.now();
    if (s != null && now.isBefore(s)) return 'This exam has not opened yet.';
    if (e != null && now.isAfter(e)) return 'This exam is closed.';
    return '';
  }

  Future<bool> _lockScreen() async {
    final mode = '${_exam['lock_mode'] ?? 'off'}';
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
    final stu = _stu!;
    final sid = (stu['id'] as num).toInt();
    if (!_resume) {
      final w = _windowMessage();
      if (w.isNotEmpty) {
        setState(() => _error = w);
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    final mode = '${_exam['lock_mode'] ?? 'off'}';
    try {
      if (!await _lockScreen()) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _status = null;
          _error = mode == 'full' ? 'This device is not set up for locked exams. Ask your invigilator for help.' : 'The exam needs screen pinning. Tap Start exam again and allow it when your device asks.';
        });
        return;
      }
      final dev = cbtDeviceInfo(ref);
      final store = CbtOfflineStore.instance;
      final prior = await store.loadRun(_base, _examId, sid);
      final nowE = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final answers = _secure!['answers'];
      final correct = answers is Map ? {for (final e in answers.entries) int.parse('${e.key}'): '${e.value}'} : null;
      final run = CbtOfflineRun(
        base: _base,
        deviceId: dev.id,
        deviceLabel: dev.label,
        code: _enteredCode,
        exam: _exam,
        packVersion: _version,
        student: stu,
        correct: correct,
        startedEpoch: prior == null ? nowE : (prior['started_epoch'] as num).toInt(),
        elapsedAtResume: prior == null ? 0 : (prior['elapsed'] as num).toInt() + max(0, nowE - (prior['saved_epoch'] as num).toInt()),
        resumedAtEpoch: nowE,
      );
      if (prior != null) {
        run.savedWarnings = (prior['warnings'] as num?)?.toInt() ?? 0;
        run.savedAnswers = {for (final e in ((prior['answers'] as Map?) ?? const {}).entries) int.parse('${e.key}'): '${e.value}'};
        run.at = {for (final e in ((prior['at'] as Map?) ?? const {}).entries) int.parse('${e.key}'): (e.value as num).toInt()};
      }
      final paper = run.buildPaper(_secure!);
      await run.saveProgress(run.savedAnswers, run.savedWarnings, run.elapsedAtResume);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => CbtExamScreen(start: paper, base: _base, deviceId: dev.id, title: '${_exam['title']}', autoSubmit: _exam['auto_submit'] != false, offline: run),
      ));
    } catch (e) {
      await cbtReleaseLock();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = null;
        _error = 'Could not start the exam. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final locked = _secure == null;
    final confirm = _stu != null;
    return PopScope(
      canPop: !confirm,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && confirm) setState(() => _stu = null);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(confirm ? 'Confirm your details' : '${_exam['title']}')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(padding: const EdgeInsets.all(20), children: [
                if (locked) ..._unlockView(cs, t) else if (!confirm) ..._regView(cs, t) else ..._confirmView(cs, t),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _unlockView(ColorScheme cs, TextTheme t) => [
        const SizedBox(height: 8),
        Icon(Icons.lock_outline, size: 52, color: cs.primary),
        const SizedBox(height: 12),
        Text('Unlock this exam', textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('Invigilator: type the exam code once. After that, students can start with their registration numbers, with no internet.', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 8),
        Text('${_exam['class']}  |  ${_exam['question_count']} questions  |  ${_exam['student_count']} students\nPack ${widget.pack['pack_version']}, downloaded ${_whenEpoch(widget.pack['saved_epoch'])}', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 20),
        TextField(
          controller: _code,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          maxLength: 12,
          onSubmitted: (_) => _unlock(),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Exam code', prefixIcon: Icon(Icons.key_outlined), counterText: ''),
        ),
        if (_status != null) ...[const SizedBox(height: 10), Text(_status!, textAlign: TextAlign.center)],
        if (_error != null) ...[const SizedBox(height: 12), ErrorBox(_error!)],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _unlock,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.lock_open),
          label: const Text('Unlock'),
        ),
      ];

  List<Widget> _regView(ColorScheme cs, TextTheme t) => [
        const SizedBox(height: 8),
        Icon(Icons.badge_outlined, size: 52, color: cs.primary),
        const SizedBox(height: 12),
        Text('Take your exam', textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('Enter your registration number.', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 20),
        TextField(
          controller: _reg,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _find(),
          inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
          decoration: const InputDecoration(labelText: 'Registration number', prefixIcon: Icon(Icons.badge_outlined)),
        ),
        if (_error != null) ...[const SizedBox(height: 12), ErrorBox(_error!)],
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: _find, icon: const Icon(Icons.arrow_forward), label: const Text('Continue')),
      ];

  List<Widget> _confirmView(ColorScheme cs, TextTheme t) {
    final st = _stu!;
    final ex = _exam;
    final photo = '${st['photo'] ?? ''}';
    Widget ph() => Container(width: 120, height: 140, color: cs.surfaceContainerHighest, child: Icon(Icons.person, size: 64, color: cs.onSurfaceVariant));
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 110, child: Text(k, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant))),
            Expanded(child: Text(v, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
          ]),
        );
    final subs = [for (final s in (ex['subjects'] as List)) '${(s as Map)['name']}'].join(', ');
    final win = _resume ? '' : _windowMessage();
    final can = !_already && win.isEmpty;
    return [
      Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: photo.isEmpty ? ph() : CachedNetworkImage(imageUrl: photo, width: 120, height: 140, fit: BoxFit.cover, placeholder: (_, __) => ph(), errorWidget: (_, __, ___) => ph()),
        ),
      ),
      const SizedBox(height: 14),
      Text('${st['name']}', textAlign: TextAlign.center, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      Text('${st['reg']}  |  ${ex['class']}', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          row('Exam', '${ex['title']}'),
          if (subs.isNotEmpty) row('Subjects', subs),
          row('Questions', '${ex['question_count']}'),
          row('Duration', '${ex['duration']} minutes'),
        ]),
      ),
      const SizedBox(height: 14),
      if (_already)
        _Note('You have already finished this exam on this device. It is waiting to be sent.', Icons.check_circle_outline, Colors.green.shade700)
      else if (win.isNotEmpty)
        _Note(win, Icons.info_outline, cs.error)
      else ...[
        Text('Before you start', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        for (final line in [
          'Check that the name and photo above are yours. If not, tell your invigilator.',
          'The timer keeps running, even if you close the app.',
          'Your answers are saved on this device as you pick them.',
          'The Back button does nothing during the exam. Use Submit when you are done.',
          'Leaving the app for 3 seconds or more counts as a warning. ${ex['auto_submit'] == false ? '' : 'At ${ex['max_warnings']} warnings your exam is submitted.'}',
          'When you finish, keep this app and connect the device to the internet so your exam can be sent.',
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
      if (_status != null) ...[const SizedBox(height: 12), _Note(_status!, Icons.push_pin_outlined, cs.primary)],
      if (_error != null) ...[const SizedBox(height: 12), ErrorBox(_error!)],
      const SizedBox(height: 16),
      if (can)
        FilledButton.icon(
          onPressed: _busy ? null : _start,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow),
          label: Text(_resume ? 'Continue exam' : 'Start exam'),
        ),
      const SizedBox(height: 8),
      TextButton(onPressed: _busy ? null : () => setState(() => _stu = null), child: Text(can ? 'This is not me' : 'Back')),
    ];
  }
}

// =====================================================================================================
// Admin side
// =====================================================================================================

/// Admin: prepare this exam for use with no internet on this device, and see what has been sent back.
Future<void> showCbtOfflineSheet(BuildContext context, {required int examId, required String title}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: _OfflineAdmin(examId: examId, title: title),
    ),
  );
}

class _OfflineAdmin extends ConsumerStatefulWidget {
  final int examId;
  final String title;
  const _OfflineAdmin({required this.examId, required this.title});
  @override
  ConsumerState<_OfflineAdmin> createState() => _OfflineAdminState();
}

class _OfflineAdminState extends ConsumerState<_OfflineAdmin> {
  final _newCode = TextEditingController();
  Map<String, dynamic>? _pack;
  Map<String, dynamic>? _log;
  String _code = '';
  int _waiting = 0;
  bool _busy = false;
  String? _status;
  String? _error;
  String? _syncError;

  String get _base => ref.read(appProvider).school?.apiBase ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _newCode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final store = CbtOfflineStore.instance;
    final p = await store.loadPack(_base, widget.examId);
    final w = (await store.listOutbox(_base, examId: widget.examId)).length;
    if (mounted) setState(() {
      _pack = p;
      _waiting = w;
    });
    try {
      final c = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'cbt/monitor', query: {'exam_id': widget.examId}) as Map);
      final code = '${(c['exam'] as Map?)?['code'] ?? ''}';
      final l = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'cbt/offline/sync', query: {'exam_id': widget.examId}) as Map);
      if (mounted) setState(() {
        _code = code;
        _log = l;
      });
    } catch (_) {
      // offline: the local part still works
    }
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Downloading the exam...';
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'cbt/offline/pack', query: {'exam_id': widget.examId}) as Map);
      await CbtOfflineStore.instance.savePack(_base, d);
      await _load();
      if (!mounted) return;
      setState(() => _busy = false);
      if (_code.isNotEmpty) {
        await _savePhotos();
      } else {
        setState(() => _status = 'Saved on this device. Use "Save student photos" while online to keep the photos too.');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() {
        _busy = false;
        _status = null;
        _error = e.message;
      });
    }
  }

  /// Unlocks the pack with the code (needs the code, and the internet only for the photos) and keeps the photos on this device.
  Future<void> _savePhotos() async {
    final p = _pack;
    if (p == null) return;
    final code = _code.isNotEmpty ? _code : '';
    if (code.isEmpty) {
      setState(() => _error = 'The exam code could not be read. Connect to the internet and open this screen again.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Saving student photos...';
    });
    final s = await cbtUnlockPack(Map<String, dynamic>.from(p['secure'] as Map), code);
    if (s == null) {
      if (mounted) setState(() {
        _busy = false;
        _status = null;
        _error = 'The pack does not match the current exam code. Download the pack again.';
      });
      return;
    }
    final urls = [for (final st in (s['students'] as List)) '${(st as Map)['photo'] ?? ''}'].where((u) => u.isNotEmpty).toList();
    var done = 0;
    for (var i = 0; i < urls.length && mounted; i += 4) {
      await Future.wait([
        for (final u in urls.skip(i).take(4))
          precacheImage(CachedNetworkImageProvider(u), context).catchError((_) {}),
      ]);
      done = min(urls.length, i + 4);
      if (mounted) setState(() => _status = 'Saving student photos... $done of ${urls.length}');
    }
    if (mounted) setState(() {
      _busy = false;
      _status = 'Photos saved on this device.';
    });
  }

  Future<void> _remove() async {
    await CbtOfflineStore.instance.deletePack(_base, widget.examId);
    await _load();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await cbtOfflineSync(ref.read(apiProvider), _base);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _waiting = r.waiting;
      _syncError = r.error;
      _status = r.waiting == 0 ? 'All finished exams were sent.' : 'Not sent yet. Connect to the internet and try again.';
    });
    _load();
  }

  Future<void> _updateCode() async {
    final c = _newCode.text.trim();
    if (c.isEmpty) return;
    await CbtOfflineStore.instance.updateOutboxCode(_base, widget.examId, c);
    _newCode.clear();
    await _send();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final p = _pack;
    final ex = p == null ? null : Map<String, dynamic>.from(p['exam'] as Map);
    final counts = _log == null ? null : Map<String, dynamic>.from(_log!['counts'] as Map);
    final items = _log == null ? <Map<String, dynamic>>[] : [for (final e in (_log!['items'] as List)) Map<String, dynamic>.from(e as Map)].where((e) => e['status'] != 'accepted' || (e['flags'] as List).isNotEmpty).toList();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
          Text('Offline exam', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w500)),
          Text(widget.title, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 14),
          if (_code.isNotEmpty) _Note('Exam code (the invigilator types it to unlock): $_code', Icons.key_outlined, cs.primary),
          const SizedBox(height: 10),
          if (ex == null)
            Text('This exam is not saved on this device yet. Download it while you are online. Then this device can run the exam with no internet.', style: t.bodyMedium)
          else ...[
            Text('Saved on this device', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('${ex['question_count']} questions  |  ${ex['student_count']} students  |  ${ex['class']}\nVersion ${p!['pack_version']}, downloaded ${_whenEpoch(p['saved_epoch'])}\nStudents ${ex['show_result'] == true ? 'will' : 'will not'} see their score on this device after submitting.', style: t.bodySmall),
          ],
          if (_status != null) ...[const SizedBox(height: 10), Text(_status!, style: t.bodySmall)],
          if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy ? null : _download,
            icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.cloud_download_outlined),
            label: Text(ex == null ? 'Download for offline use' : 'Download again (update)'),
          ),
          if (ex != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: _busy ? null : _savePhotos, icon: const Icon(Icons.photo_library_outlined), label: const Text('Save student photos on this device')),
            const SizedBox(height: 8),
            TextButton.icon(onPressed: _busy ? null : _remove, icon: Icon(Icons.delete_outline, color: cs.error), label: Text('Remove from this device', style: TextStyle(color: cs.error))),
          ],
          const Divider(height: 28),
          Text('Finished exams', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(_waiting == 0 ? 'Nothing waiting to be sent on this device.' : '$_waiting finished exam${_waiting == 1 ? '' : 's'} waiting on this device.', style: t.bodyMedium),
          if (_syncError != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_syncError!, style: TextStyle(color: cs.error, fontSize: 12.5))),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _busy ? null : _send, icon: const Icon(Icons.cloud_upload_outlined), label: const Text('Send now')),
          const SizedBox(height: 8),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('The exam code was changed'),
            subtitle: const Text('Enter the new code so waiting exams can be sent'),
            children: [
              TextField(controller: _newCode, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Current exam code')),
              const SizedBox(height: 8),
              FilledButton(onPressed: _busy ? null : _updateCode, child: const Text('Update and send')),
            ],
          ),
          if (counts != null) ...[
            const Divider(height: 28),
            Text('Received by the school', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Accepted ${counts['accepted']}  |  Duplicates ${counts['duplicate']}  |  Rejected ${counts['rejected']}', style: t.bodyMedium),
            for (final e in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${e['name']}  (${e['reg_number']})'),
                subtitle: Text('${e['status']}  |  ${(e['flags'] as List).join(', ')}  |  ${e['device']}'),
              ),
          ],
        ]),
      ),
    );
  }
}
