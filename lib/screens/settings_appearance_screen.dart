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
  int _tab = -1; // 0 = from your logo, 1 = presets (-1 until loaded)
  HSVColor _hsv = HSVColor.fromAHSV(1, 225, 0.70, 1);
  bool _dragging = false; // true while a finger is on the colour picker (stops the page scrolling)

  @override
  void initState() {
    super.initState();
    _hex.addListener(_onHex);
    _load();
  }

  static String _hexOf(Color c) {
    String h(double v) => (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#${h(c.r)}${h(c.g)}${h(c.b)}';
  }

  // Keeps the picker in step with the code box (presets, typing, loading) without losing the hue on greys.
  void _onHex() {
    if (_valid && _hexOf(_hsv.toColor()) != _value) _hsv = HSVColor.fromColor(parseHexColor(_value));
    setState(() {});
  }

  void _fromPicker(HSVColor h) {
    _hsv = h;
    _hex.text = _hexOf(h.toColor());
  }

  @override
  void dispose() {
    _hex.removeListener(_onHex);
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
        if (_tab < 0) _tab = _logoColors.isNotEmpty ? 0 : 1;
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

  Widget _apHeader(BuildContext context) {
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
                Text('Appearance', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Set your school\'s look and brand colour', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Icon(Icons.palette, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            const SizedBox(width: 8),
          ]),
        ),
      ),
    );
  }

  // A grid that always fills the full width: 5 columns when the count divides evenly, otherwise 4.
  Widget _swatchWrap(List<Map<String, String>> items, ColorScheme cs) {
    final cols = items.length % 5 == 0 ? 5 : 4;
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += cols) {
      rows.add(Row(children: [
        for (var j = 0; j < cols; j++)
          Expanded(
            child: i + j < items.length ? _swatch(items[i + j], cs) : const SizedBox.shrink(),
          ),
      ]));
    }
    return Column(children: rows);
  }

  Widget _swatch(Map<String, String> s, ColorScheme cs) {
    final on = _value == s['hex'];
    return Tooltip(
      message: s['name'] == s['hex'] ? '${s['hex']}' : '${s['name']}  ${s['hex']}',
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 58, maxHeight: 58),
            child: AspectRatio(
              aspectRatio: 1,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _hex.text = s['hex']!,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: parseHexColor(s['hex']),
                    shape: BoxShape.circle,
                    border: Border.all(color: on ? cs.onSurface : Colors.transparent, width: 3),
                  ),
                  child: on ? const Icon(Icons.check, color: Colors.white, size: 22) : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabPill(String label, int i, ColorScheme cs) {
    final on = _tab == i;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _tab = i),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? cs.primary.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? cs.primary : cs.onSurfaceVariant)),
        ),
      ),
    );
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
    final t = Theme.of(context).textTheme;
    final preview = parseHexColor(_valid ? _value : _saved);
    final onPreview = preview.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    final showLogo = _tab == 0 && _logoColors.isNotEmpty;
    return Scaffold(
      body: Column(children: [
        _apHeader(context),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : ListView(physics: _dragging ? const NeverScrollableScrollPhysics() : null, padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), children: [
                      SettingsGroup(
                        title: 'School colour',
                        hint: 'Used on the app, website and reports.',
                        icon: Icons.colorize,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                if (_logoColors.isNotEmpty) _tabPill('From your logo', 0, cs),
                                _tabPill('Colour presets', 1, cs),
                              ]),
                              const SizedBox(height: 14),
                              _swatchWrap(
                                showLogo ? [for (final c in _logoColors) {'name': c, 'hex': c}] : _presets,
                                cs,
                              ),
                              const SizedBox(height: 14),
                              Divider(height: 1, color: cs.outlineVariant),
                              const SizedBox(height: 14),
                              Text('Pick any colour', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text('Drag the circle on the colour area, then slide the bar to change the shade.',
                                  style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                              const SizedBox(height: 12),
                              _SvPad(hsv: _hsv, onChanged: _fromPicker, onDrag: (d) => setState(() => _dragging = d)),
                              const SizedBox(height: 12),
                              _HueBar(hsv: _hsv, onChanged: _fromPicker, onDrag: (d) => setState(() => _dragging = d)),
                              const SizedBox(height: 14),
                              Divider(height: 1, color: cs.outlineVariant),
                              const SizedBox(height: 14),
                              Text('Or type a colour code', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 10),
                              Row(children: [
                                Container(
                                  width: 48,
                                  height: 52,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    border: Border.all(color: cs.outlineVariant),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text('#', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _hex,
                                    autocorrect: false,
                                    decoration: InputDecoration(
                                      hintText: '#4a6bff',
                                      errorText: _hex.text.isNotEmpty && !_valid ? 'Use a code like #4a6bff' : null,
                                      suffixIcon: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Container(decoration: BoxDecoration(color: preview, shape: BoxShape.circle)),
                                      ),
                                    ),
                                  ),
                                ),
                              ]),
                              const SizedBox(height: 14),
                              Container(
                                height: 52,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: preview, borderRadius: BorderRadius.circular(14)),
                                child: Text(_presetName.isEmpty ? (_valid ? _value : _saved) : _presetName,
                                    style: TextStyle(fontWeight: FontWeight.w800, color: onPreview)),
                              ),
                            ]),
                          ),
                        ],
                      ),
                      SettingsGroup(
                        title: 'Preview',
                        icon: Icons.visibility_outlined,
                        children: [
                          Container(
                            height: 52,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(color: preview, borderRadius: BorderRadius.circular(14)),
                            child: Row(children: [
                              Icon(Icons.school, color: onPreview),
                              const SizedBox(width: 10),
                              Expanded(child: Text('School App', style: TextStyle(fontWeight: FontWeight.w700, color: onPreview))),
                              Icon(Icons.menu, color: onPreview),
                            ]),
                          ),
                        ],
                      ),
                    ]),
        ),
        if (!_loading && _error == null)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: FilledButton.icon(
                onPressed: _dirty && !_saving ? _save : null,
                icon: _saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.check),
                label: const Text('Save colour'),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Saturation (left to right) and brightness (bottom to top) of the chosen hue. Drag anywhere on it.
class _SvPad extends StatelessWidget {
  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;
  final ValueChanged<bool> onDrag;
  const _SvPad({required this.hsv, required this.onChanged, required this.onDrag});

  static const double _h = 190;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      void upd(Offset p) {
        final s = (p.dx / w).clamp(0.0, 1.0);
        final v = 1 - (p.dy / _h).clamp(0.0, 1.0);
        onChanged(hsv.withSaturation(s).withValue(v));
      }

      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          onDrag(true);
          upd(e.localPosition);
        },
        onPointerMove: (e) => upd(e.localPosition),
        onPointerUp: (_) => onDrag(false),
        onPointerCancel: (_) => onDrag(false),
        child: SizedBox(width: w, height: _h, child: CustomPaint(painter: _SvPainter(hsv))),
      );
    });
  }
}

class _SvPainter extends CustomPainter {
  final HSVColor hsv;
  _SvPainter(this.hsv);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(16));
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(
      r,
      Paint()..shader = LinearGradient(colors: [Colors.white, HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor()]).createShader(r),
    );
    canvas.drawRect(
      r,
      Paint()
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Colors.black])
            .createShader(r),
    );
    canvas.restore();
    final p = Offset(hsv.saturation * size.width, (1 - hsv.value) * size.height);
    canvas.drawCircle(p, 14, Paint()..color = Colors.black.withValues(alpha: 0.35)..style = PaintingStyle.stroke..strokeWidth = 5);
    canvas.drawCircle(p, 13, Paint()..color = hsv.toColor());
    canvas.drawCircle(p, 13, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(covariant _SvPainter old) => old.hsv != hsv;
}

/// The rainbow bar that sets the hue. Drag the round handle or touch anywhere on the bar.
class _HueBar extends StatelessWidget {
  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;
  final ValueChanged<bool> onDrag;
  const _HueBar({required this.hsv, required this.onChanged, required this.onDrag});

  static const double _h = 36;
  static const double _pad = 16;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      void upd(Offset p) {
        final f = ((p.dx - _pad) / (w - _pad * 2)).clamp(0.0, 1.0);
        onChanged(hsv.withHue(f * 359.999));
      }

      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          onDrag(true);
          upd(e.localPosition);
        },
        onPointerMove: (e) => upd(e.localPosition),
        onPointerUp: (_) => onDrag(false),
        onPointerCancel: (_) => onDrag(false),
        child: SizedBox(width: w, height: _h, child: CustomPaint(painter: _HuePainter(hsv.hue))),
      );
    });
  }
}

class _HuePainter extends CustomPainter {
  final double hue;
  _HuePainter(this.hue);

  @override
  void paint(Canvas canvas, Size size) {
    final track = Rect.fromLTWH(0, size.height / 2 - 9, size.width, 18);
    final colors = [for (var i = 0; i <= 6; i++) HSVColor.fromAHSV(1, i * 60.0, 1, 1).toColor()];
    canvas.drawRRect(
      RRect.fromRectAndRadius(track, const Radius.circular(9)),
      Paint()..shader = LinearGradient(colors: colors).createShader(track),
    );
    final x = 16 + (size.width - 32) * (hue / 360);
    final c = Offset(x, size.height / 2);
    canvas.drawCircle(c, 15, Paint()..color = Colors.black.withValues(alpha: 0.35)..style = PaintingStyle.stroke..strokeWidth = 5);
    canvas.drawCircle(c, 14, Paint()..color = HSVColor.fromAHSV(1, hue, 1, 1).toColor());
    canvas.drawCircle(c, 14, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(covariant _HuePainter old) => old.hue != hue;
}
