import 'package:flutter/material.dart';
import '../core/thermal_printer.dart';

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
    final problem = await ThermalPrinter.check();
    if (problem != null) {
      _error = problem;
    } else {
      try {
        _paired = await ThermalPrinter.paired();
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
        Text('Paired printers', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
        const SizedBox(height: 6),
        if (_loading)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else ...[
          if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_error!, style: TextStyle(color: Colors.red.shade600))),
          for (final p in _paired)
            Card(
              child: ListTile(
                leading: const Icon(Icons.bluetooth),
                title: Text(p.name.isEmpty ? p.mac : p.name),
                subtitle: Text(p.mac),
                trailing: p.mac == _mac ? Icon(Icons.check_circle, color: Colors.green.shade600) : null,
                onTap: () async {
                  await ThermalPrinter.save(p.mac, p.name.isEmpty ? p.mac : p.name);
                  _say('Printer chosen: ${p.name}');
                  _load();
                },
              ),
            ),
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
