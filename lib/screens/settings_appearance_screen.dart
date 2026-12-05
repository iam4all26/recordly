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
  // Replaced by the website's presets from the server (same names and codes).
  List<Map<String, String>> _presets = const [
    {'name': 'Kainuwa Blue', 'hex': '#4a6bff'},
  ];
  List<String> _logoColors = const [];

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
        final ps = (d['presets'] as List?) ?? const [];
        if (ps.isNotEmpty) {
          _presets = [for (final p in ps) {'name': '${(p as Map)['name']}', 'hex': '${p['hex']}'.toLowerCase()}];
        }
        _logoColors = [for (final c in ((d['logo_colors'] as List?) ?? const [])) '$c'.toLowerCase()];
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

  Widget _swatchWrap(List<Map<String, String>> items, ColorScheme cs) {
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final s in items)
        Tooltip(
          message: s['name'] == s['hex'] ? '${s['hex']}' : '${s['name']}  ${s['hex']}',
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _hex.text = s['hex']!,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: parseHexColor(s['hex']),
                shape: BoxShape.circle,
                border: Border.all(color: _value == s['hex'] ? cs.onSurface : cs.outlineVariant, width: _value == s['hex'] ? 3 : 1),
              ),
            ),
          ),
        ),
    ]);
  }

  String get _presetName {
    for (final p in _presets) {
      if (p['hex'] == (_valid ? _value : _saved)) return p['name']!;
    }
    return '';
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
                      if (_logoColors.isNotEmpty) ...[
                        const Text('From your logo', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        _swatchWrap([for (final c in _logoColors) {'name': c, 'hex': c}], cs),
                        const SizedBox(height: 16),
                      ],
                      const Text('Colour presets', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      _swatchWrap(_presets, cs),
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
                        child: Text(_presetName.isEmpty ? 'Preview' : _presetName,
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
