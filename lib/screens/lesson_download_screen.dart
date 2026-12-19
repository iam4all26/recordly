import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/lesson_pack.dart';
import '../core/offline.dart';
import '../core/state.dart';
import 'settings_widgets.dart';
import 'widgets.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String lessonPackWhen(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.day} ${_months[t.month - 1]} ${t.year}, ${two(t.hour)}:${two(t.minute)}';
}

String _size(int b) {
  if (b <= 0) return '0 KB';
  if (b >= 1073741824) return '${(b / 1073741824).toStringAsFixed(1)} GB';
  if (b >= 1048576) return '${(b / 1048576).toStringAsFixed(1)} MB';
  return '${math.max(1, (b / 1024).round())} KB';
}

Widget _ldHeader(BuildContext context) {
  return CurvedHeader(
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
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Offline lessons', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text('Save your lessons on this phone', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(Icons.download_for_offline, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

/// Downloads every lesson of the teacher's classes and subjects so they can be opened without internet.
class LessonDownloadScreen extends ConsumerStatefulWidget {
  final bool autoStart;
  const LessonDownloadScreen({super.key, this.autoStart = false});

  @override
  ConsumerState<LessonDownloadScreen> createState() => _LessonDownloadScreenState();
}

class _LessonDownloadScreenState extends ConsumerState<LessonDownloadScreen> {
  bool _media = true;

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(lessonDownloadProvider.notifier).start(media: _media);
      });
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove downloaded lessons?'),
        content: const Text('The lessons, videos and audio saved on this phone will be deleted. You can download them again any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    await LessonPack.clear(OfflineStore.scopeOf(ref.read(appProvider)));
    ref.invalidate(lessonPackSummaryProvider);
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Downloaded lessons removed.')));
    }
  }

  Widget _kv(String k, String v) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 120, child: Text(k, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))),
        Expanded(child: Text(v, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
      ]),
    );
  }

  Widget _savedCard(PackSummary? s) {
    final cs = Theme.of(context).colorScheme;
    final empty = s == null || s.isEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ColorTile(empty ? Icons.cloud_off : Icons.offline_pin, color: empty ? Colors.grey : Colors.green.shade600, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(empty ? 'Nothing saved yet' : (s.complete ? 'Saved on this phone' : 'Partly saved'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              Text(
                  empty
                      ? 'Download your lessons to read them without internet.'
                      : (s.complete ? 'You can open these lessons without internet.' : 'The last download did not finish. Tap Update to finish it.'),
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            ]),
          ),
        ]),
        if (!empty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              if (s.term.isNotEmpty) _kv('Term', s.term),
              _kv('Subjects', '${s.subjects}'),
              _kv('Lesson notes', '${s.notes}'),
              _kv('Videos and audio', s.mediaFiles == 0 ? 'None saved' : '${s.mediaFiles} files, ${_size(s.mediaBytes)}'),
              _kv('Last updated', lessonPackWhen(s.savedAt!)),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _subjectRow(SubjectProgress p) {
    final cs = Theme.of(context).colorScheme;
    final shown = p.total == 0 ? 0 : math.min(p.done, p.total);
    Widget icon;
    if (p.status == 'done') {
      icon = Icon(Icons.check_circle, size: 22, color: Colors.green.shade600);
    } else if (p.status == 'working') {
      icon = const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4));
    } else {
      icon = Icon(Icons.schedule, size: 22, color: cs.onSurfaceVariant);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(p.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
              const SizedBox(width: 8),
              Text(p.total == 0 ? (p.status == 'done' ? 'Nothing yet' : '') : '$shown / ${p.total}',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ]),
            if (p.total > 0) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(minHeight: 6, value: p.status == 'done' ? 1 : shown / p.total),
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _progressCard(DownloadState d) {
    final cs = Theme.of(context).colorScheme;
    final total = d.total;
    final shown = total == 0 ? 0 : math.min(d.done, total);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(d.running ? 'Downloading' : 'Last download', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          if (total > 0) Text('$shown of $total lessons', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(minHeight: 8, value: total == 0 ? (d.running ? null : 0) : shown / total),
        ),
        if (d.stage.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(d.stage, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ],
        if (d.media && d.mediaTotal > 0) ...[
          const SizedBox(height: 4),
          Text('Videos and audio: ${d.mediaDone} of ${d.mediaTotal}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ],
        if (d.subjects.isNotEmpty) ...[
          const SizedBox(height: 10),
          Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
          const SizedBox(height: 4),
          for (final p in d.subjects) _subjectRow(p),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(lessonDownloadProvider);
    final sum = ref.watch(lessonPackSummaryProvider).valueOrNull;
    final hasSaved = sum != null && !sum.isEmpty;
    return Scaffold(
      body: Column(children: [
        _ldHeader(context),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            _savedCard(sum),
            const SizedBox(height: 14),
            SettingsGroup(
              title: 'What to save',
              hint: 'Every lesson note for your classes and subjects is saved. Choose whether to include the files too.',
              icon: Icons.tune,
              children: [
                SwitchRow(
                  title: 'Videos and audio files',
                  subtitle: 'Uses more data and storage. YouTube links are kept as links and still need internet.',
                  icon: Icons.smart_display_outlined,
                  value: _media,
                  onChanged: d.running ? null : (v) => setState(() => _media = v),
                ),
              ],
            ),
            if (d.error != null) ...[ErrorBox(d.error!), const SizedBox(height: 12)],
            if (d.result != null && !d.running) ...[InfoChip(d.result!), const SizedBox(height: 12)],
            if (d.running)
              OutlinedButton.icon(
                onPressed: () => ref.read(lessonDownloadProvider.notifier).stop(),
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('Stop'),
              )
            else
              FilledButton.icon(
                onPressed: () => ref.read(lessonDownloadProvider.notifier).start(media: _media),
                icon: const Icon(Icons.download),
                label: Text(hasSaved ? 'Update my downloads' : 'Download all my lessons'),
              ),
            const SizedBox(height: 6),
            Text('Keep the app open and stay connected while it downloads. Lessons already saved are kept if it stops.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            if (d.subjects.isNotEmpty) ...[const SizedBox(height: 16), _progressCard(d)],
            if (hasSaved && !d.running) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _remove,
                icon: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                label: Text('Remove downloads from this phone', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}
