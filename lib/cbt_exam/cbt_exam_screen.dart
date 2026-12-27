import 'dart:async';
import 'dart:convert';
import 'cbt_calculator.dart';
import 'cbt_offline_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kiosk_mode/kiosk_mode.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../screens/widgets.dart';

/// Question text from the website can hold simple HTML (line breaks, entities). Show it as plain text.
String _plain(String s) {
  return s
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll('&amp;', '&')
      .trim();
}

/// Lets go of screen pinning / lock task. Safe to call when nothing is pinned.
Future<void> cbtReleaseLock() async {
  try {
    await stopKioskMode();
  } catch (_) {}
}

/// The exam itself. The server keeps the clock and the warning count; this screen only shows the paper and sends answers.
/// Rules while it is open: Back does nothing, the screen stays awake and full, and leaving the app for 3 seconds or more counts as a warning.
class CbtExamScreen extends ConsumerStatefulWidget {
  /// The answer of POST cbtx/start (token, questions, saved answers, time left, warnings).
  final Map<String, dynamic> start;
  final String base;
  final String deviceId;
  final String title;
  final bool autoSubmit;
  /// Set when the exam is sat from a downloaded pack with no connection needed.
  final CbtOfflineRun? offline;
  const CbtExamScreen({super.key, required this.start, required this.base, required this.deviceId, required this.title, this.autoSubmit = true, this.offline});
  @override
  ConsumerState<CbtExamScreen> createState() => _CbtExamScreenState();
}

class _CbtExamScreenState extends ConsumerState<CbtExamScreen> with WidgetsBindingObserver {
  static const _grace = Duration(seconds: 3);

  bool _started = false;
  bool _done = false;
  bool _ended = false; // the admin released this device or the pass is no longer valid
  String _token = '';
  Map<String, dynamic>? _result; // null when the school hides results

  List<Map<String, dynamic>> _subjects = [];
  List<Map<String, dynamic>> _questions = [];
  final Map<int, String> _answers = {};
  final Map<int, String> _pending = {}; // not yet confirmed by the server
  int _subject = 0; // index into _subjects
  int _index = 0; // index inside the subject's questions
  int _warnings = 0;
  int _maxWarnings = 3;
  bool _calcAllowed = true; // the admin can switch the calculator off for an exam
  final Set<int> _visited = {}; // questions the student has opened, to count the skipped ones
  int _serverWait = 0; // seconds the admin's minimum time still had to run when the server told us
  int _minAnswered = 0; // the admin's minimum number of answered questions before Submit
  String _mustKind = 'time'; // what forced the submit: time | warnings

  // clock: seconds left at the moment the server told us, counted down with a Stopwatch (changing the phone clock does nothing)
  int _serverLeft = 0;
  final Stopwatch _since = Stopwatch();
  Timer? _tick;
  Timer? _flushTimer;
  bool _flushing = false;
  bool _submitting = false;
  int _pendingWarn = 0; // warnings counted on this phone, not yet confirmed by the server
  bool _sendingWarn = false;
  bool _mustSubmit = false; // time is up or too many warnings: submitting until it goes through
  String _mustMsg = '';
  String _storeKey = ''; // where unsent answers and warnings are kept on this phone
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _apply(widget.start);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _flushTimer?.cancel();
    _unlockScreen();
    super.dispose();
  }

  bool get _off => widget.offline != null;
  int _elapsedOff() => (_durationOff() - _left).clamp(0, 1 << 30).toInt();
  int _durationOff() => widget.offline!.durationSeconds;

  void _saveOffline() {
    final r = widget.offline;
    if (r == null) return;
    r.saveProgress(Map<int, String>.from(_answers), _warnings, _elapsedOff());
  }

  int get _left => (_serverLeft - _since.elapsed.inSeconds).clamp(0, 1 << 30).toInt();

  void _lockScreen() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _unlockScreen() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    // lets go of screen pinning / lock task if the school uses it (no effect when it is not on)
    cbtReleaseLock();
  }

  void _syncState(Map d) {
    if (d['remaining_seconds'] != null) {
      _serverLeft = (d['remaining_seconds'] as num).toInt();
      _since
        ..reset()
        ..start();
    }
    if (d['warnings'] != null) _warnings = (d['warnings'] as num).toInt() + _pendingWarn;
    if (d['max_warnings'] != null) _maxWarnings = (d['max_warnings'] as num).toInt();
    if (d['submit_wait'] != null) _serverWait = (d['submit_wait'] as num).toInt();
    if (d['min_answered'] != null) _minAnswered = (d['min_answered'] as num).toInt();
  }

  int get _waitLeft => (_serverWait - _since.elapsed.inSeconds).clamp(0, 1 << 30).toInt();

  /// Answers still needed before Submit works (the admin's minimum, never more than the paper has).
  int get _answersNeeded {
    final need = _minAnswered > _questions.length ? _questions.length : _minAnswered;
    final n = need - _answers.length;
    return n > 0 ? n : 0;
  }

  /// Why Submit cannot be used yet, or empty when it can.
  String get _submitBlock {
    if (_waitLeft > 0) return 'You can submit in ${_clock(_waitLeft)}.';
    if (_answersNeeded > 0) return 'Answer $_answersNeeded more question${_answersNeeded == 1 ? '' : 's'} before you submit.';
    return '';
  }

  Future<dynamic> _call(String path, Map<String, dynamic> body) =>
      ref.read(apiProvider).request('POST', widget.base, 'cbtx/$path', body: {...body, 'token': _token, 'device_id': widget.deviceId});

  /// Loads the paper the server sent when the exam was started.
  void _apply(Map<String, dynamic> d) {
    _token = '${d['token']}';
    _calcAllowed = d['calculator'] != false;
    _syncState(d);
    _subjects = ((d['subjects'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _questions = ((d['questions'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final a = (d['answers'] as Map?) ?? const {};
    _answers
      ..clear()
      ..addAll({for (final k in a.keys) int.parse('$k'): '${a[k]}'});
    _storeKey = d['attempt_id'] != null ? 'cbt_pend_${d['attempt_id']}' : '';
    _restorePending();
    _subject = 0;
    _index = 0;
    _started = true;
    _lockScreen();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  /// Unsent answers and warnings survive the app being closed while offline.
  void _savePending() {
    if (_storeKey.isEmpty) return;
    final prefs = ref.read(prefsProvider);
    if (_pending.isEmpty && _pendingWarn == 0) {
      prefs.remove(_storeKey);
    } else {
      prefs.setString(_storeKey, jsonEncode({'a': {for (final e in _pending.entries) '${e.key}': e.value}, 'w': _pendingWarn}));
    }
  }

  void _restorePending() {
    if (_storeKey.isEmpty) return;
    try {
      final raw = ref.read(prefsProvider).getString(_storeKey);
      if (raw == null) return;
      final m = jsonDecode(raw) as Map;
      final valid = {for (final q in _questions) (q['id'] as num).toInt()};
      for (final e in ((m['a'] as Map?) ?? const {}).entries) {
        final id = int.tryParse('${e.key}');
        if (id != null && valid.contains(id)) {
          _answers[id] = '${e.value}';
          _pending[id] = '${e.value}';
        }
      }
      final w = (m['w'] as num?)?.toInt() ?? 0;
      if (w > 0) {
        _pendingWarn = w;
        _warnings += w;
      }
    } catch (_) {}
  }

  void _forceSubmit(String why, {String kind = 'time'}) {
    if (_mustSubmit || _done) return;
    setState(() {
      _mustKind = kind;
      _mustSubmit = true;
      _mustMsg = why;
    });
  }

  /// Sends warnings that could not be sent before (the phone was offline). The server adds them to the count.
  Future<void> _sendWarnings() async {
    if (_off) {
      _pendingWarn = 0;
      _saveOffline();
      return;
    }
    if (_sendingWarn || _pendingWarn <= 0 || _done) return;
    _sendingWarn = true;
    final n = _pendingWarn;
    try {
      final d = Map<String, dynamic>.from(await _call('warning', {'count': n}) as Map);
      _pendingWarn = (_pendingWarn - n).clamp(0, 1 << 20).toInt();
      _savePending();
      if (!mounted) return;
      if (d['submitted'] == true) {
        await _finish(d);
        return;
      }
      _syncState(d);
      setState(() {});
    } catch (e) {
      if (e is ApiException && e.code == 'session_ended') _sessionEnded();
      // offline: stays counted on this phone and is sent later
    } finally {
      _sendingWarn = false;
    }
  }

  /// The admin released this device: nothing more can be sent from here.
  void _sessionEnded() {
    _tick?.cancel();
    _flushTimer?.cancel();
    _unlockScreen();
    if (!mounted) return;
    setState(() => _ended = true);
  }

  int _tickCount = 0;
  void _onTick() {
    if (!mounted || _done) return;
    _tickCount++;
    if (_left <= 0) _forceSubmit('Time is up.');
    if (_mustSubmit && !_submitting) {
      _submit(auto: true);
      return;
    }
    if (_pendingWarn > 0 && _tickCount % 5 == 0) _sendWarnings();
    // retry unsent answers every 5 seconds
    if (_pending.isNotEmpty && _tickCount % 5 == 0) {
      _flush();
    } else if (_tickCount % 20 == 0) {
      _flush(ping: true); // also tells us if the admin released this device
    }
    setState(() {});
  }

  List<Map<String, dynamic>> get _current {
    if (_subjects.isEmpty) return _questions;
    final id = (_subjects[_subject]['id'] as num).toInt();
    return _questions.where((q) => (q['subject_id'] as num).toInt() == id).toList();
  }

  void _pick(int qid, String opt) {
    HapticFeedback.selectionClick();
    setState(() {
      _answers[qid] = opt;
      _pending[qid] = opt;
    });
    if (_off) {
      _pending.clear();
      widget.offline!.notePick(qid, _elapsedOff());
      _saveOffline();
      return;
    }
    _flushTimer?.cancel();
    _flushTimer = Timer(const Duration(milliseconds: 400), _flush);
    _savePending();
  }

  /// Sends the answers waiting in the queue. Anything that fails stays in the queue for the next try.
  Future<bool> _flush({bool ping = false}) async {
    if (_off) {
      _pending.clear();
      return true;
    }
    if (_flushing || (_pending.isEmpty && !ping)) return _pending.isEmpty;
    _flushing = true;
    final batch = Map<int, String>.from(_pending);
    try {
      final d = Map<String, dynamic>.from(await _call('answer', {
        'answers': [for (final e in batch.entries) {'question_id': e.key, 'selected': e.value}],
      }) as Map);
      batch.forEach((k, v) {
        if (_pending[k] == v) _pending.remove(k);
      });
      _savePending();
      if (d['submitted'] == true && mounted && !_done) {
        await _finish(d);
      } else if (mounted) {
        _syncState(d);
      }
    } catch (e) {
      if (e is ApiException && e.code == 'session_ended') _sessionEnded();
      // otherwise the answers stay in _pending
    } finally {
      _flushing = false;
    }
    return _pending.isEmpty;
  }

  Future<void> _finishOffline(String endedBy) async {
    final r = widget.offline!;
    try {
      final shown = Map<int, String>.from(_answers);
      final elapsed = _elapsedOff();
      await r.finish(shown, _warnings, elapsed, endedBy);
      final res = r.localResult(shown, _questions);
      unawaited(cbtOfflineSync(ref.read(apiProvider), r.base).catchError((_) => CbtSyncSummary(0, 0, 0, null)));
      await _finish({'result': res});
    } catch (_) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save the exam on this device. Try Submit again.')));
      }
    }
  }

  Future<void> _finish(Map d) async {
    _tick?.cancel();
    _flushTimer?.cancel();
    _unlockScreen();
    _pending.clear();
    _pendingWarn = 0;
    if (_storeKey.isNotEmpty) ref.read(prefsProvider).remove(_storeKey);
    if (!mounted) return;
    setState(() {
      _done = true;
      _result = d['result'] is Map ? Map<String, dynamic>.from(d['result'] as Map) : null;
    });
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitting || _done) return;
    if (!auto) {
      final block = _submitBlock;
      if (block.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(block)));
        return;
      }
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Submit exam?'),
          content: Text('You answered ${_answers.length} of ${_questions.length} questions. You cannot change your answers after you submit.'),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(104, 48), backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Return'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(104, 48), backgroundColor: Colors.green.shade700, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _submitting = true);
    if (_off) {
      await _finishOffline(auto ? _mustKind : 'student');
      return;
    }
    // answers first; if the phone is offline the exam is not submitted and the student is told
    for (var i = 0; i < 3 && _pending.isNotEmpty; i++) {
      await _flush();
      if (_pending.isNotEmpty) await Future.delayed(const Duration(seconds: 1));
    }
    if (_pending.isNotEmpty && !auto) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your answers could not be sent. Check your connection and try Submit again.')));
      }
      return;
    }
    await _sendWarnings();
    if (_done || !mounted) return;
    try {
      final d = Map<String, dynamic>.from(await _call('submit', <String, dynamic>{if (auto) 'auto': _mustKind}) as Map);
      await _finish(d);
    } catch (e) {
      if (e is ApiException && e.code == 'session_ended') {
        _sessionEnded();
      } else if (mounted) {
        setState(() => _submitting = false);
        // an automatic submit keeps trying every second without bothering the student
        if (!auto) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not submit. Check your connection and try again.')));
      }
    }
  }

  // ---- leaving the app counts as a warning ----
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_started || _done) return;
    if (state == AppLifecycleState.paused) {
      _leftAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _leftAt != null) {
      final away = DateTime.now().difference(_leftAt!);
      _leftAt = null;
      _lockScreen();
      if (away >= _grace) _warn();
    }
  }

  Future<void> _warn() async {
    // counted on the phone straight away, so it works offline too; the server is told as soon as it can be
    _pendingWarn++;
    _warnings++;
    _savePending();
    if (mounted) setState(() {});
    _sendWarnings();
    if (widget.autoSubmit && _warnings >= _maxWarnings) {
      _forceSubmit('You reached $_maxWarnings warnings.', kind: 'warnings');
      return;
    }
    if (!mounted || _done) return;
    {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 40),
          title: Text('Warning $_warnings of $_maxWarnings'),
          content: Text(widget.autoSubmit
              ? 'You left the exam screen. If you do this again, your exam will be submitted automatically when you reach $_maxWarnings warnings.'
              : 'You left the exam screen. This has been recorded and your teacher can see it.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Back to exam'))],
        ),
      );
    }
  }

  String _clock(int s) {
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
    final mm = m.toString().padLeft(2, '0'), ss = x.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  void _next() {
    final list = _current;
    setState(() {
      if (_index < list.length - 1) {
        _index++;
      } else if (_subject < _subjects.length - 1) {
        _subject++;
        _index = 0;
      }
    });
  }

  void _prev() {
    setState(() {
      if (_index > 0) {
        _index--;
      } else if (_subject > 0) {
        _subject--;
        _index = _current.length - 1;
      }
    });
  }

  /// Keyboard (tablets with a keyboard): N / right arrow next, P / left arrow previous, A to D (or 1 to 4) answer, S submit.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent || _submitting || _done || !_started) return KeyEventResult.ignored;
    final hw = HardwareKeyboard.instance;
    if (hw.isControlPressed || hw.isAltPressed || hw.isMetaPressed) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final list = _current;
    if (k == LogicalKeyboardKey.keyN || k == LogicalKeyboardKey.arrowRight) {
      _next();
    } else if (k == LogicalKeyboardKey.keyP || k == LogicalKeyboardKey.arrowLeft) {
      _prev();
    } else if (k == LogicalKeyboardKey.keyS) {
      _submit();
    } else if (k == LogicalKeyboardKey.keyK) {
      if (_calcAllowed) showCbtCalculator(context);
    } else {
      const keys = {
        'A': [LogicalKeyboardKey.keyA, LogicalKeyboardKey.digit1, LogicalKeyboardKey.numpad1],
        'B': [LogicalKeyboardKey.keyB, LogicalKeyboardKey.digit2, LogicalKeyboardKey.numpad2],
        'C': [LogicalKeyboardKey.keyC, LogicalKeyboardKey.digit3, LogicalKeyboardKey.numpad3],
        'D': [LogicalKeyboardKey.keyD, LogicalKeyboardKey.digit4, LogicalKeyboardKey.numpad4],
      };
      for (final en in keys.entries) {
        if (en.value.contains(k)) {
          if (list.isNotEmpty && _index < list.length) _pick((list[_index]['id'] as num).toInt(), en.key);
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _navigator() {
    final list = _current;
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Questions', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < list.length; i++)
                InkWell(
                  onTap: () {
                    Navigator.pop(c);
                    setState(() => _index = i);
                  },
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _answers.containsKey((list[i]['id'] as num).toInt()) ? Theme.of(context).colorScheme.primary : Colors.transparent,
                      border: Border.all(color: i == _index ? Colors.orange : Theme.of(context).colorScheme.outline, width: i == _index ? 2.5 : 1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w700, color: _answers.containsKey((list[i]['id'] as num).toInt()) ? Theme.of(context).colorScheme.onPrimary : null)),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_ended) return _endedView();
    if (_done) return _doneView();
    if (_mustSubmit) return _forcedView();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You cannot leave during the exam. Use Submit when you are finished.')));
        }
      },
      child: _paper(),
    );
  }

  Widget _paper() {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final list = _current;
    if (_index >= list.length) _index = list.isEmpty ? 0 : list.length - 1;
    final q = list.isEmpty ? null : list[_index];
    final qid = q == null ? 0 : (q['id'] as num).toInt();
    if (qid != 0) _visited.add(qid);
    var before = 0;
    for (var i = 0; i < _subject && i < _subjects.length; i++) {
      final sid = (_subjects[i]['id'] as num).toInt();
      before += _questions.where((x) => (x['subject_id'] as num).toInt() == sid).length;
    }
    final qNo = list.isEmpty ? 0 : before + _index + 1;
    // skipped = opened, left and still not answered (the question on screen does not count yet)
    final skipped = _questions.where((x) {
      final id = (x['id'] as num).toInt();
      return id != qid && _visited.contains(id) && !_answers.containsKey(id);
    }).length;
    final left = _left;
    final low = left <= 300;
    final lastOfAll = _subject == _subjects.length - 1 && _index == list.length - 1;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(children: [
              Expanded(child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
              if (_calcAllowed) IconButton(tooltip: 'Calculator (K)', onPressed: () => showCbtCalculator(context), icon: const Icon(Icons.calculate_outlined)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: (low ? cs.error : cs.primary).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.timer_outlined, size: 18, color: low ? cs.error : cs.primary),
                  const SizedBox(width: 6),
                  Text(_clock(left), style: TextStyle(fontWeight: FontWeight.w800, color: low ? cs.error : cs.primary)),
                ]),
              ),
            ]),
          ),
          if (_subjects.length > 1)
            SizedBox(
              height: 46,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (var i = 0; i < _subjects.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('${_subjects[i]['name']}'),
                      selected: i == _subject,
                      onSelected: (_) => setState(() {
                        _subject = i;
                        _index = 0;
                      }),
                    ),
                  ),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(children: [
              Text('Answered: ${_answers.length}', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: Colors.green.shade700)),
              const SizedBox(width: 14),
              Text('Skipped: $skipped', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: Colors.orange.shade800)),
              const Spacer(),
              Text('Q $qNo/${_questions.length}', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w800)),
            ]),
          ),
          if (_warnings > 0)
            Container(
              width: double.infinity,
              color: Colors.orange.withValues(alpha: 0.15),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text('Warnings: $_warnings of $_maxWarnings', style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.deepOrange)),
            ),
          Expanded(
            child: q == null
                ? const Center(child: Text('No questions in this subject.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    Text(_plain('${q['q']}'), style: t.titleMedium?.copyWith(height: 1.4)),
                    const SizedBox(height: 18),
                    for (final k in const ['A', 'B', 'C', 'D'])
                      if (_plain('${(q['options'] as Map)[k]}').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _pick(qid, k),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: _answers[qid] == k ? cs.primary.withValues(alpha: 0.12) : null,
                                border: Border.all(color: _answers[qid] == k ? cs.primary : cs.outlineVariant, width: _answers[qid] == k ? 2 : 1),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                CircleAvatar(
                                  radius: 14,
                                  backgroundColor: _answers[qid] == k ? cs.primary : cs.surfaceContainerHighest,
                                  child: Text(k, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _answers[qid] == k ? cs.onPrimary : cs.onSurface)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: Text(_plain('${(q['options'] as Map)[k]}'), style: t.bodyLarge)),
                              ]),
                            ),
                          ),
                        ),
                  ]),
          ),
          if (_pending.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('Saving your answers...', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ),
          if (MediaQuery.of(context).size.width >= 600)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('Keyboard: A to D answer  |  N next  |  P previous  |  S submit', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed: (_index > 0 || _subject > 0) ? _prev : null,
                    icon: const Icon(Icons.chevron_left, size: 20),
                    label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Prev (P)', maxLines: 1)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed: _navigator,
                    icon: const Icon(Icons.grid_view, size: 18),
                    label: const Text('All', maxLines: 1),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed: lastOfAll ? null : _next,
                    child: const FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [Text('Next (N)', maxLines: 1), SizedBox(width: 4), Icon(Icons.chevron_right, size: 20)])),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _submitting || _submitBlock.isNotEmpty ? null : () => _submit(),
                  icon: _submitting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                  label: Text(_waitLeft > 0 ? 'Submit in ${_clock(_waitLeft)}' : (_answersNeeded > 0 ? 'Answer $_answersNeeded more to submit' : 'Submit (S)')),
                ),
              ),
            ]),
          ),
        ]),
      ),
      ),
    );
  }

  Widget _endedView() {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.lock_outline, size: 64, color: Colors.red.shade600),
            const SizedBox(height: 16),
            Text('Exam closed on this device', textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text('Your invigilator has moved this exam. Your answers are saved. Ask your invigilator for help.', textAlign: TextAlign.center, style: t.bodyMedium),
            const SizedBox(height: 24),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
          ]),
        ),
      ),
    );
  }

  Widget _forcedView() {
    final t = Theme.of(context).textTheme;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 20),
              Text('Submitting your exam', textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text('$_mustMsg Keep the app open and connected to the internet until it is done.', textAlign: TextAlign.center, style: t.bodyMedium),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _doneView() {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), automaticallyImplyLeading: false),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        const SizedBox(height: 20),
        Icon(Icons.check_circle, size: 72, color: Colors.green.shade600),
        const SizedBox(height: 14),
        Text(_off ? 'Exam saved' : 'Exam submitted', textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (r == null)
          Text(_off ? 'Your exam is saved on this device and will be sent when the device is online. Your teacher will share the result.' : 'Your answers have been recorded. Your teacher will share the result.', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant))
        else ...[
          Text('${r['correct']} out of ${r['total']}', textAlign: TextAlign.center, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
          if (_off) Text('Confirmed after it is sent', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 14),
          for (final s in ((r['subjects'] as List?) ?? const []))
            ListTile(
              dense: true,
              title: Text('${(s as Map)['subject']}'),
              trailing: Text('${s['correct']} / ${s['total']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ],
        const SizedBox(height: 24),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
      ]),
    );
  }
}
