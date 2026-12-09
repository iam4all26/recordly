import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfx/pdfx.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Receipt design: pick a design and paper size, choose what shows, see a real sample, save.
class ReceiptSettingsScreen extends ConsumerStatefulWidget {
  const ReceiptSettingsScreen({super.key});

  @override
  ConsumerState<ReceiptSettingsScreen> createState() => _ReceiptSettingsScreenState();
}

class _ReceiptSettingsScreenState extends ConsumerState<ReceiptSettingsScreen> {
  List<Map<String, dynamic>> _designs = [], _papers = [];
  String _design = 'standard', _paper = '80mm';
  bool _logo = true, _balance = true, _footer = true, _sig = false;
  final _footerText = TextEditingController();
  bool _loading = true, _saving = false, _previewLoading = false;
  String? _error, _previewError;
  int _token = 0;
  final Map<String, List<Uint8List>> _previews = {};

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _footerText.dispose();
    super.dispose();
  }

  String get _key => '$_design|$_paper|${_logo ? 1 : 0}|${_balance ? 1 : 0}|${_footer ? 1 : 0}|${_sig ? 1 : 0}|${_footerText.text.trim()}';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'fees/receipt/design') as Map);
      _designs = _maps(d['designs']);
      _papers = _maps(d['papers']);
      final s = Map<String, dynamic>.from(d['settings'] as Map);
      _design = '${s['design']}';
      _paper = '${s['paper']}';
      _logo = '${s['show_logo']}' == '1' || s['show_logo'] == true;
      _balance = '${s['show_balance']}' == '1' || s['show_balance'] == true;
      _footer = '${s['show_footer']}' == '1' || s['show_footer'] == true;
      _sig = '${s['show_signature']}' == '1' || s['show_signature'] == true;
      _footerText.text = '${s['footer_text'] ?? ''}';
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
    if (_error == null) _loadPreview();
  }

  Future<void> _loadPreview({bool force = false}) async {
    final key = _key;
    if (force) _previews.remove(key);
    if (_previews.containsKey(key)) {
      setState(() {
        _previewError = null;
        _previewLoading = false;
      });
      return;
    }
    final token = ++_token;
    setState(() {
      _previewLoading = true;
      _previewError = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'fees/receipt/design/preview', query: {
        'design': _design,
        'paper': _paper,
        'logo': _logo ? 1 : 0,
        'balance': _balance ? 1 : 0,
        'footer': _footer ? 1 : 0,
        'signature': _sig ? 1 : 0,
        'footer_text': _footerText.text.trim(),
      }) as Map);
      final doc = await PdfDocument.openData(base64Decode('${d['pdf']}'));
      final pages = <Uint8List>[];
      try {
        for (var i = 1; i <= doc.pagesCount && i <= 2; i++) {
          final page = await doc.getPage(i);
          final img = await page.render(width: page.width * 3, height: page.height * 3, format: PdfPageImageFormat.png, backgroundColor: '#FFFFFF');
          await page.close();
          if (img != null) pages.add(img.bytes);
        }
      } finally {
        await doc.close();
      }
      if (pages.isEmpty) throw 'empty';
      _previews[key] = pages;
    } on ApiException catch (e) {
      if (token == _token) _previewError = e.message;
    } catch (_) {
      if (token == _token) _previewError = 'Could not show the preview.';
    }
    if (mounted && token == _token) setState(() => _previewLoading = false);
  }

  void _change(VoidCallback f) {
    setState(f);
    _loadPreview();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _ctrl.authed('POST', 'fees/receipt/design/save', body: {
        'design': _design,
        'paper': _paper,
        'show_logo': _logo,
        'show_balance': _balance,
        'show_footer': _footer,
        'footer_text': _footerText.text.trim(),
        'show_signature': _sig,
      });
      if (mounted) _say('Receipt design saved. New receipts will use it.');
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
    } catch (_) {
      if (mounted) _say('Could not save. Check your connection.');
    }
    if (mounted) setState(() => _saving = false);
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  void _openFull(List<Uint8List> pages) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Sample receipt')),
        body: InteractiveViewer(minScale: 1, maxScale: 5, child: ListView(children: [for (final b in pages) Image.memory(b, fit: BoxFit.fitWidth)])),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final pages = _previews[_key];
    return Scaffold(
      appBar: AppBar(title: const Text('Receipt design')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _error == null) ...[
            Text('Design', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            LayoutBuilder(builder: (context, c) {
              final w = (c.maxWidth - 10) / 2;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                for (final d in _designs)
                  SizedBox(
                    width: w,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _change(() => _design = '${d['key']}'),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _design == '${d['key']}' ? cs.primary : Theme.of(context).dividerColor, width: _design == '${d['key']}' ? 3 : 1),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${d['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text('${d['desc']}', style: t.bodySmall, maxLines: 5, overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                    ),
                  ),
              ]);
            }),
            const SizedBox(height: 14),
            PickField<String>(
              value: _paper,
              decoration: const InputDecoration(labelText: 'Paper'),
              items: [for (final p in _papers) DropdownMenuItem(value: '${p['key']}', child: Text('${p['name']}'))],
              onChanged: (v) => _change(() => _paper = v ?? '80mm'),
            ),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show school logo'), value: _logo, onChanged: (v) => _change(() => _logo = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show balance'), value: _balance, onChanged: (v) => _change(() => _balance = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show signature line'), value: _sig, onChanged: (v) => _change(() => _sig = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show my own footer line'), value: _footer, onChanged: (v) => _change(() => _footer = v)),
            if (_footer)
              TextField(
                controller: _footerText,
                maxLength: 160,
                decoration: const InputDecoration(labelText: 'Your footer line (optional)', helperText: 'App by RECORDLY (www.recordly.ng) is always printed under it'),
                onSubmitted: (_) => _loadPreview(),
                onEditingComplete: _loadPreview,
              ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text('Sample', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
              IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh), onPressed: _previewLoading ? null : () => _loadPreview(force: true)),
            ]),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: cs.primary, width: 2), color: Colors.grey.shade200),
              child: _previewLoading
                  ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
                  : _previewError != null
                      ? Padding(padding: const EdgeInsets.all(16), child: Text(_previewError!))
                      : pages == null
                          ? const SizedBox(height: 120)
                          : GestureDetector(
                              onTap: () => _openFull(pages),
                              child: Column(children: [for (final b in pages) Padding(padding: const EdgeInsets.only(bottom: 6), child: Image.memory(b, fit: BoxFit.fitWidth))]),
                            ),
            ),
            const SizedBox(height: 4),
            Text('Tap the sample to zoom.', style: t.bodySmall),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Use this receipt design'),
            ),
          ],
        ]),
      ),
    );
  }
}
