import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../core/theme.dart';
import 'settings_widgets.dart';
import 'widgets.dart';

/// School colour. Saving also re-colours the app straight away. Admin only.
class SettingsAppearanceScreen extends ConsumerStatefulWidget {
  const SettingsAppearanceScreen({super.key});

  @override
  ConsumerState<SettingsAppearanceScreen> createState() => _SettingsAppearanceScreenState();
}

class _SettingsAppearanceScreenState extends ConsumerState<SettingsAppearanceScreen> {
  static const _swatches = [
    '#4a6bff', '#2563eb', '#0891b2', '#0d9488', '#16a34a', '#65a30d',
    '#ca8a04', '#ea580c', '#dc2626', '#db2777', '#9333ea', '#4f46e5',
    '#0f172a', '#475569',
  ];

  final _hex = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _saved = '';

  @override
  void initState() {
    super.initState();
    _hex.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  String get _value {
    var v = _hex.text.trim().toLowerCase();
    if (v.isNotEmpty && !v.startsWith('#')) v = '#$v';
    return v;
  }

  bool get _valid => RegExp(r'^#[0-9a-f]{6}$').hasMatch(_value);
  bool get _dirty => !_loading && _valid && _value != _saved;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(
          await ref.read(appProvider.notifier).authed('GET', 'appearance') as Map);
      if (!mounted) return;
      setState(() {
        _saved = (d['theme_color'] ?? '#4a6bff').toString().toLowerCase();
        _hex.text = _saved;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final ctrl = ref.read(appProvider.notifier);
      final d = Map<String, dynamic>.from(
          await ctrl.authed('POST', 'appearance', body: {'theme_color': _value}) as Map);
      final c = (d['theme_color'] ?? _value).toString();
      await ctrl.applyThemeColor(c);
      if (!mounted) return;
      setState(() {
        _saved = c;
        _saving = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Theme updated.')));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final preview = parseHexColor(_valid ? _value : _saved);
    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
              : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
                  SettingsGroup(
                    title: 'School colour',
                    hint: 'Used on the app, the website and PDF reports.',
                    children: [
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        for (final s in _swatches)
                          InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => _hex.text = s,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: parseHexColor(s),
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: _value == s ? cs.onSurface : Colors.transparent, width: 3),
                              ),
                            ),
                          ),
                      ]),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _hex,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: 'Colour code',
                          hintText: '#4a6bff',
                          errorText: _hex.text.isNotEmpty && !_valid ? 'Use a code like #4a6bff' : null,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: preview, borderRadius: BorderRadius.circular(14)),
                        child: Text('Preview',
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: preview.computeLuminance() > 0.55 ? Colors.black : Colors.white)),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _dirty && !_saving ? _save : null,
                      child: _saving
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Save colour'),
                    ),
                  ),
                ]),
    );
  }
}
