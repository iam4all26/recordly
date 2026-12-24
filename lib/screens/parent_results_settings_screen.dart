import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard, RkTile, RkButton, RkInfo;
import 'widgets.dart';

/// Admin: how parents open their child's report sheet in the app (free, PIN, or free for the current term only).
class ParentResultsSettingsScreen extends ConsumerStatefulWidget {
  const ParentResultsSettingsScreen({super.key});

  @override
  ConsumerState<ParentResultsSettingsScreen> createState() => _ParentResultsSettingsScreenState();
}

class _ParentResultsSettingsScreenState extends ConsumerState<ParentResultsSettingsScreen> {
  String _mode = 'pin';
  bool _timetable = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  static const _options = [
    ['pin', 'PIN for every term', 'Parents need a result PIN each time, like the website result checker.', Icons.pin],
    ['free_current', 'Free for the current term', 'The current term is free. Earlier terms need a result PIN.', Icons.event_available],
    ['free', 'Always free', 'Parents open every report sheet of their children without a PIN.', Icons.lock_open],
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'settings/parent-results') as Map;
      _mode = '${d['results_access']}';
      _timetable = d['timetable'] == true;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    String msg;
    try {
      await ref.read(appProvider.notifier).authed('POST', 'settings/parent-results/save', body: {'results_access': _mode, 'timetable': _timetable});
      msg = 'Saved.';
    } on ApiException catch (e) {
      msg = e.message;
    } catch (_) {
      msg = 'Could not save. Check your connection.';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        const RkHeader('Parent portal', subtitle: 'What parents can open in the app'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          child: _loading
              ? const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
              : _error != null
                  ? ErrorBox(_error!)
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (final o in _options)
                        RkCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          accent: _mode == o[0] ? cs.primary : null,
                          onTap: () => setState(() => _mode = o[0] as String),
                          child: Row(children: [
                            RkTile(o[3] as IconData, color: _mode == o[0] ? cs.primary : cs.outline),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(o[1] as String, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                                Text(o[2] as String, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                              ]),
                            ),
                            Icon(_mode == o[0] ? Icons.radio_button_checked : Icons.radio_button_off, color: _mode == o[0] ? cs.primary : cs.outline),
                          ]),
                        ),
                      const SizedBox(height: 4),
                      RkCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Row(children: [
                          RkTile(Icons.calendar_view_week, color: _timetable ? cs.primary : cs.outline),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Parents can see the timetable', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                              Text('Shows each child\'s class timetable. Off by default.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                            ]),
                          ),
                          Switch(value: _timetable, onChanged: (v) => setState(() => _timetable = v)),
                        ]),
                      ),
                      const RkInfo('Results options apply to the parent app. The website result checker still uses PINs.', icon: Icons.info_outline),
                      const SizedBox(height: 14),
                      RkButton('Save', icon: Icons.check, busy: _saving, onPressed: _save),
                    ]),
        ),
      ]),
    );
  }
}
