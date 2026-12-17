import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// School setting: must a subject be assigned to a teacher before marks can be entered for it?
class ScoreEntrySettingsScreen extends ConsumerStatefulWidget {
  const ScoreEntrySettingsScreen({super.key});

  @override
  ConsumerState<ScoreEntrySettingsScreen> createState() => _ScoreEntrySettingsScreenState();
}

class _ScoreEntrySettingsScreenState extends ConsumerState<ScoreEntrySettingsScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _require = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'settings/scores') as Map);
      _require = d['require_assignment'] != false;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _set(bool v) async {
    final old = _require;
    setState(() {
      _require = v;
      _saving = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(
          await ref.read(appProvider.notifier).authed('POST', 'settings/scores/save', body: {'require_assignment': v}) as Map);
      _require = d['require_assignment'] != false;
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('Saved.')));
      }
    } on ApiException catch (e) {
      _require = old;
      _error = e.message;
    } catch (_) {
      _require = old;
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _seHeader(BuildContext context) {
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
                Text('Score entry', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Control how teachers enter student scores', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Icon(Icons.assignment_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            const SizedBox(width: 8),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _seHeader(context),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                  if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 12)],
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        ColorTile(Icons.groups_outlined, color: cs.primary, size: 44),
                        const SizedBox(width: 14),
                        Expanded(child: Text('Subject assignment', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                      ]),
                      const SizedBox(height: 16),
                      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                        Expanded(
                          child: Text('Require assignment before score entry', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, height: 1.25)),
                        ),
                        const SizedBox(width: 10),
                        Switch(value: _require, onChanged: _saving ? null : _set),
                      ]),
                      const SizedBox(height: 8),
                      Text(
                        _require
                            ? 'On: marks can only be entered for subjects that are assigned to a teacher for the class, session and term. '
                                'Assign teachers under Classes and subjects.'
                            : 'Off: every subject of a class can have marks entered, even when no teacher is assigned to it. '
                                'Who entered or changed each mark is still recorded in the score history.',
                        style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant, height: 1.45),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      Icon(Icons.info_outline, color: cs.primary),
                      const SizedBox(width: 10),
                      Expanded(child: Text('This applies to the website and to the app.', style: t.bodyMedium)),
                    ]),
                  ),
                ]),
        ),
      ]),
    );
  }
}
