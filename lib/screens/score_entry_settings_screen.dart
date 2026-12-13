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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Score entry')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 12)],
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      ColorTile(Icons.assignment_ind_outlined, color: cs.primary, size: 44),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text('Subject assignment', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _require,
                      onChanged: _saving ? null : _set,
                      title: const Text('Require assignment before score entry', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _require
                          ? 'On: marks can only be entered for subjects that are assigned to a teacher for the class, session and term. '
                              'Assign teachers under Classes and subjects.'
                          : 'Off: every subject of a class can have marks entered, even when no teacher is assigned to it. '
                              'Who entered or changed each mark is still recorded in the score history.',
                      style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.4),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              Text('This applies to the website and to the app.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ]),
    );
  }
}
