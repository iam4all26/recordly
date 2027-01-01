import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/thermal_printer.dart';

enum _Kind { printer, other }

final _printerWords = RegExp(
  r'print|pos[-_ ]?\d|^pos|mpt|mtp|xgr|rpp|pt[-_ ]?\d|zj[-_ ]|xp[-_ ]|gp[-_ ]|goojprt|bisofice|xprinter|thermal|receipt|epson|tm[-_ ]|sunmi|blueprint|spp[-_ ]?r|cn[-_ ]?s\d|bixolon|citizen|star[-_ ]|hprt|munbyn|rongta|netum|issyzonepos',
  caseSensitive: false,
);
final _audioWords = RegExp(r'pod|bud|speaker|headset|headphone|earphone|earbud|jbl|sound|audio|tws|walkman|soundcore|boom|neckband|\bzpt', caseSensitive: false);
final _phoneWords = RegExp(r'tecno|itel|infinix|samsung|galaxy|redmi|xiaomi|poco|iphone|oppo|vivo|realme|nokia|huawei|honor|pixel|oneplus|phone|\bs\d{2}\b', caseSensitive: false);
final _otherWords = RegExp(r'router|tv|watch|band|car|keyboard|mouse|gamepad|controller|fit|mi\s', caseSensitive: false);

_Kind _kindOf(String name) => _printerWords.hasMatch(name) ? _Kind.printer : _Kind.other;

/// A short, friendly guess of what a non-printer device is.
({IconData icon, String label}) _guess(String name) {
  if (_audioWords.hasMatch(name)) return (icon: Icons.headphones, label: 'Looks like headphones or a speaker');
  if (_phoneWords.hasMatch(name)) return (icon: Icons.smartphone, label: 'Looks like a phone');
  if (_otherWords.hasMatch(name)) return (icon: Icons.devices_other, label: 'Looks like another device');
  return (icon: Icons.bluetooth, label: 'Not recognised as a printer');
}

/// Pick the Bluetooth receipt printer once, test it, and set how dark it prints.
class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({super.key});

  @override
  State<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  String? _name, _mac, _error;
  List<({String name, String mac})> _paired = [];
  bool _loading = true, _printing = false;
  int _dark = 160;
  int _pace = 40;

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
    final s = await ThermalPrinter.saved();
    _name = s?.name;
    _mac = s?.mac;
    _dark = await ThermalPrinter.darkness();
    _pace = await ThermalPrinter.pace();
    final problem = await ThermalPrinter.check();
    if (problem != null) {
      _error = problem;
    } else {
      try {
        _paired = await ThermalPrinter.paired();
        // Likely printers first, everything else after (each group in name order).
        _paired.sort((a, b) {
          final ka = _kindOf(a.name).index, kb = _kindOf(b.name).index;
          if (ka != kb) return ka.compareTo(kb);
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
        if (_paired.isEmpty) _error = 'No paired printer found. Turn the printer on, pair it in your phone Bluetooth settings (PIN 0000 or 1234), then come back.';
      } catch (_) {
        _error = 'The paired printers could not be read.';
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _test() async {
    setState(() => _printing = true);
    final err = await ThermalPrinter.printTest();
    if (!mounted) return;
    setState(() => _printing = false);
    _say(err ?? 'Test page sent to the printer.');
  }

  Future<void> _resetDefaults() async {
    await ThermalPrinter.setDarkness(160);
    await ThermalPrinter.setPace(60);
    if (!mounted) return;
    setState(() {
      _dark = 160;
      _pace = 60;
    });
    _say('Darkness and sending speed are back to the default.');
  }

  /// Prints a PDF saved on this phone (for example a receipt downloaded from the website).
  Future<void> _printFile() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
    if (res == null || res.files.isEmpty) return;
    final bytes = res.files.first.bytes;
    if (bytes == null) {
      _say('That file could not be read.');
      return;
    }
    setState(() => _printing = true);
    final err = await ThermalPrinter.printPdf(bytes);
    if (!mounted) return;
    setState(() => _printing = false);
    _say(err ?? 'Sent to the printer.');
  }

  Future<void> _choose(({String name, String mac}) p) async {
    await ThermalPrinter.save(p.mac, p.name.isEmpty ? p.mac : p.name);
    _say('Printer chosen: ${p.name}');
    _load();
  }

  Widget _printerTile(({String name, String mac}) p, ColorScheme cs) => Card(
        child: ListTile(
          leading: Icon(Icons.print_outlined, color: cs.primary),
          title: Text(p.name.isEmpty ? p.mac : p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(p.mac),
          trailing: p.mac == _mac ? Icon(Icons.check_circle, color: Colors.green.shade600) : null,
          onTap: () => _choose(p),
        ),
      );

  Widget _otherTile(({String name, String mac}) p, ColorScheme cs) {
    final g = _guess(p.name);
    return Opacity(
      opacity: 0.6,
      child: Card(
        elevation: 0,
        color: cs.onSurface.withOpacity(0.05),
        child: ListTile(
          dense: true,
          leading: Icon(g.icon, color: cs.onSurfaceVariant),
          title: Text(p.name.isEmpty ? p.mac : p.name, style: TextStyle(color: cs.onSurfaceVariant)),
          subtitle: Text('${g.label}  \u2022  ${p.mac}', style: const TextStyle(fontSize: 11.5)),
          trailing: p.mac == _mac ? Icon(Icons.check_circle, color: Colors.green.shade600) : null,
          onTap: () => _choose(p),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Receipt printer')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: ListTile(
            leading: Icon(Icons.print_outlined, color: cs.primary),
            title: Text(_name ?? 'No printer chosen', style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(_mac ?? 'Choose one of the paired printers below.'),
            trailing: _mac == null
                ? null
                : TextButton(
                    onPressed: () async {
                      await ThermalPrinter.forget();
                      _load();
                    },
                    child: const Text('Remove'),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        if (_mac != null)
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _printing ? null : _test,
            icon: _printing ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Icon(Icons.receipt_long),
            label: const Text('Print a test page'),
          ),
        if (_mac != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _printing ? null : _printFile,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Print a PDF from this phone'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text('Choose a receipt PDF you downloaded, for example from the website. Every page is printed.', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ),
        ],
        const SizedBox(height: 18),
        Text('Print darkness', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
        Slider(
          value: _dark.toDouble(),
          min: 90,
          max: 220,
          divisions: 13,
          label: '$_dark',
          onChanged: (v) => setState(() => _dark = v.round()),
          onChangeEnd: (v) => ThermalPrinter.setDarkness(v.round()),
        ),
        Text('Too light? Move right. Too heavy or smudged? Move left. Then print a test page again.', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        const SizedBox(height: 18),
        Text('Sending speed', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
        Slider(
          value: _pace.toDouble(),
          min: 10,
          max: 90,
          divisions: 8,
          label: _pace <= 25 ? 'Fast' : (_pace <= 55 ? 'Normal' : 'Slow and safe'),
          onChanged: (v) => setState(() => _pace = v.round()),
          onChangeEnd: (v) => ThermalPrinter.setPace(v.round()),
        ),
        Text('If the printer stops halfway or prints garbage, move this to the right (slower) and test again.', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
          onPressed: _resetDefaults,
          icon: const Icon(Icons.restart_alt),
          label: const Text('Reset darkness and speed to default'),
        ),
        const SizedBox(height: 18),
        Text('Printers', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
        const SizedBox(height: 6),
        if (_loading)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else ...[
          if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_error!, style: TextStyle(color: Colors.red.shade600))),
          if (_paired.any((p) => _kindOf(p.name) == _Kind.printer)) ...[
            for (final p in _paired.where((p) => _kindOf(p.name) == _Kind.printer)) _printerTile(p, cs),
          ] else if (_paired.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('No device looks like a printer. Pair the printer in your phone Bluetooth settings, or pick it from the list below.', style: TextStyle(color: cs.onSurfaceVariant)),
            ),
          if (_paired.any((p) => _kindOf(p.name) == _Kind.other)) ...[
            const SizedBox(height: 14),
            Text('Other Bluetooth devices', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant.withOpacity(0.7))),
            const SizedBox(height: 6),
            for (final p in _paired.where((p) => _kindOf(p.name) == _Kind.other)) _otherTile(p, cs),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Look again'),
          ),
        ],
      ]),
    );
  }
}
