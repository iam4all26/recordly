import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkCard, RkTile, RkSheetTop;
import 'widgets.dart';

/// The admin's spoken briefing (the website's voice assistant). The server (GET admin/voice) decides what is said:
/// a greeting, an introduction and a list of briefing cards, each with its own script. The app only shows and speaks
/// what it receives, so new reports added on the server appear here without an app update.

Future<Map<String, dynamic>> fetchVoiceBriefing(WidgetRef ref) async {
  final d = await ref.read(appProvider.notifier).authed('GET', 'admin/voice');
  return Map<String, dynamic>.from(d as Map);
}

/// Mic button: loads the briefing and opens it.
Future<void> openVoiceBriefing(BuildContext context, WidgetRef ref) async {
  final m = ScaffoldMessenger.of(context);
  void say(String s) => m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));
  try {
    final d = await fetchVoiceBriefing(ref);
    if (!context.mounted) return;
    if (d['enabled'] != true) {
      say('The voice assistant is switched off. Turn it on in Settings, Voice assistant.');
      return;
    }
    await showVoiceBriefing(context, d);
  } on ApiException catch (e) {
    say(e.message);
  } catch (_) {
    say('Could not load the briefing. Check your connection.');
  }
}

Future<void> showVoiceBriefing(BuildContext context, Map<String, dynamic> data, {bool autoIntro = false}) {
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _VoiceSheet(data, autoIntro),
  );
}

IconData _iconFor(String k) {
  switch (k) {
    case 'today':
      return Icons.today;
    case 'weekly':
      return Icons.bar_chart;
    case 'term':
      return Icons.pie_chart;
    default:
      return Icons.record_voice_over;
  }
}

class _VoiceSheet extends StatefulWidget {
  final Map<String, dynamic> data;
  final bool autoIntro;
  const _VoiceSheet(this.data, this.autoIntro);

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> {
  final FlutterTts _tts = FlutterTts();
  String? _playing; // 'intro' or a section key
  String _text = '';
  bool _ready = false;
  bool _closed = false;

  Map<String, dynamic> get _voice => widget.data['voice'] is Map ? Map<String, dynamic>.from(widget.data['voice'] as Map) : {};

  @override
  void initState() {
    super.initState();
    _setup();
  }

  double _num(dynamic v, double d) => v is num ? v.toDouble() : (double.tryParse('$v') ?? d);

  Future<void> _setup() async {
    try {
      await _tts.setLanguage('en-GB');
      // the website rate runs 0.1 to 2 (1 = normal); the phone engine runs 0 to 1 (0.5 = normal)
      await _tts.setSpeechRate((_num(_voice['rate'], 1) / 2).clamp(0.1, 1.0));
      await _tts.setPitch(_num(_voice['pitch'], 1).clamp(0.5, 2.0));
      await _tts.setVolume(_num(_voice['volume'], 1).clamp(0.0, 1.0));
      _tts.setCompletionHandler(() {
        if (mounted) setState(() => _playing = null);
      });
      _tts.setCancelHandler(() {
        if (mounted) setState(() => _playing = null);
      });
      _tts.setErrorHandler((_) {
        if (mounted) setState(() => _playing = null);
      });
      _ready = true;
    } catch (_) {
      _ready = false;
    }
    if (widget.autoIntro && !_closed) {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (mounted && !_closed) _play('intro', '${widget.data['intro'] ?? ''}');
    }
  }

  Future<void> _play(String key, String text) async {
    if (text.trim().isEmpty) return;
    setState(() {
      _playing = key;
      _text = text;
    });
    if (!_ready) return; // the written text below still shows
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      if (mounted) setState(() => _playing = null);
    }
  }

  Future<void> _stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
    if (mounted) setState(() => _playing = null);
  }

  @override
  void dispose() {
    _closed = true;
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final sections = (widget.data['sections'] as List? ?? const []).whereType<Map>().toList();
    final working = widget.data['is_working_day'] != false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          RkSheetTop(Icons.mic, '${widget.data['greeting'] ?? 'Hello'}', subtitle: working ? 'Select a briefing to listen to' : 'Non-working day'),
          const SizedBox(height: 14),
          RkCard(
            margin: const EdgeInsets.only(bottom: 10),
            onTap: () => _play('intro', '${widget.data['intro'] ?? ''}'),
            child: Row(children: [
              const RkTile(Icons.graphic_eq),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('System check', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text('Alerts and what needs attention', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              Icon(_playing == 'intro' ? Icons.volume_up : Icons.play_arrow_rounded, color: cs.primary),
            ]),
          ),
          for (var i = 0; i < sections.length; i++)
            RkCard(
              margin: const EdgeInsets.only(bottom: 10),
              onTap: () => _play('${sections[i]['key']}', '${sections[i]['script'] ?? ''}'),
              child: Row(children: [
                RkTile(_iconFor('${sections[i]['icon']}'), color: accentAt(i)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${sections[i]['title']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    Text('${sections[i]['subtitle'] ?? ''}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
                Icon(_playing == '${sections[i]['key']}' ? Icons.volume_up : Icons.play_arrow_rounded, color: accentAt(i)),
              ]),
            ),
          if (_text.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
              child: Text(_text, style: t.bodyMedium?.copyWith(height: 1.4)),
            ),
          Row(children: [
            if (_playing != null)
              Expanded(child: OutlinedButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_rounded), label: const Text('Stop')))
            else
              const Spacer(),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Dismiss assistant'))),
          ]),
        ]),
      ),
    );
  }
}
