import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfx/pdfx.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Receipt design: pick a design and paper size, choose what shows, see a real sample, save.
class ReceiptSettingsScreen extends ConsumerStatefulWidget {
  const ReceiptSettingsScreen({super.key});

  @override
  ConsumerState<ReceiptSettingsScreen> createState() => _ReceiptSettingsScreenState();
}

class _ReceiptSettingsScreenState extends ConsumerState<ReceiptSettingsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);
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
    _tab.dispose();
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
        body: Column(children: [
          RkHeader('Sample receipt', subtitle: 'Pinch to zoom'),
          Expanded(child: InteractiveViewer(minScale: 1, maxScale: 5, child: ListView(children: [for (final b in pages) Image.memory(b, fit: BoxFit.fitWidth)]))),
        ]),
      ),
    ));
  }

  IconData _designIcon(String k) {
    switch (k) {
      case 'compact':
        return Icons.view_stream_outlined;
      case 'detailed':
        return Icons.list_alt_outlined;
      case 'minimal':
        return Icons.crop_portrait_outlined;
      default:
        return Icons.receipt_long_outlined;
    }
  }

  void _settings() {
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Receipt settings', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              PickCard<String>(
                value: _paper,
                label: 'Paper',
                icon: Icons.description_outlined,
                items: [for (final p in _papers) DropdownMenuItem(value: '${p['key']}', child: Text('${p['name']}'))],
                onChanged: (v) {
                  _change(() => _paper = v ?? '80mm');
                  set(() {});
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _footerText,
                maxLength: 160,
                decoration: const InputDecoration(labelText: 'Your footer line (optional)', helperText: 'App by RECORDLY (www.recordly.ng) is always printed under it'),
                onSubmitted: (_) => _loadPreview(),
                onEditingComplete: _loadPreview,
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () {
                  _loadPreview();
                  Navigator.pop(ctx);
                },
                child: const Text('Done'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _opt(ColorScheme cs, String label, bool v, ValueChanged<bool> on) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
          Switch(value: v, onChanged: on),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pages = _previews[_key];
    return Scaffold(
      body: Column(children: [
        CurvedHeader(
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
                const Expanded(child: Text('Receipt Design', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
              ]),
            ),
          ),
        ),
        TabBar(
          controller: _tab,
          indicatorColor: cs.primary,
          labelColor: cs.primary,
          unselectedLabelColor: cs.onSurfaceVariant,
          labelStyle: const TextStyle(fontWeight: FontWeight.w800),
          tabs: const [Tab(text: 'Design'), Tab(text: 'Preview')],
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : TabBarView(controller: _tab, children: [
                      ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 16), children: [
                        const Text('Choose a design', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        for (final d in _designs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => _change(() => _design = '${d['key']}'),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _design == '${d['key']}' ? cs.primary.withValues(alpha: 0.08) : cs.surface,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: _design == '${d['key']}' ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6), width: _design == '${d['key']}' ? 2 : 1),
                                ),
                                child: Row(children: [
                                  Icon(_design == '${d['key']}' ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: _design == '${d['key']}' ? cs.primary : cs.outline),
                                  const SizedBox(width: 10),
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(13)),
                                    child: Icon(_designIcon('${d['key']}'), color: cs.primary),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('${d['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                      Text('${d['desc']}', maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                                    ]),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: _settings,
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                            ),
                            child: Row(children: [
                              Icon(Icons.settings_outlined, color: cs.primary),
                              const SizedBox(width: 12),
                              const Expanded(child: Text('Settings', style: TextStyle(fontWeight: FontWeight.w800))),
                              Text(_papers.where((p) => '${p['key']}' == _paper).map((p) => '${p['name']}').join(), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                            ]),
                          ),
                        ),
                      ]),
                      RefreshIndicator(
                        onRefresh: () => _loadPreview(force: true),
                        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 16), children: [
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                            ),
                            child: Column(children: [
                              Row(children: [
                                const Expanded(child: Text('Options', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                                IconButton(tooltip: 'Reload', icon: Icon(Icons.refresh, color: cs.primary), onPressed: _previewLoading ? null : () => _loadPreview(force: true)),
                              ]),
                              _opt(cs, 'Show logo', _logo, (v) => _change(() => _logo = v)),
                              _opt(cs, 'Show balance', _balance, (v) => _change(() => _balance = v)),
                              _opt(cs, 'Show signature line', _sig, (v) => _change(() => _sig = v)),
                              _opt(cs, 'Show footer line', _footer, (v) => _change(() => _footer = v)),
                            ]),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.primary.withValues(alpha: 0.5), width: 1.5), color: cs.surfaceContainerHighest.withValues(alpha: 0.6)),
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
                          const SizedBox(height: 6),
                          Text('Tap the sample to zoom.', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                        ]),
                      ),
                    ]),
        ),
        if (!_loading && _error == null)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                  label: const Text('Use this design'),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
