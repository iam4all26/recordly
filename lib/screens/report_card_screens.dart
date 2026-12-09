import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfx/pdfx.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

int _i(dynamic v) => (v as num).toInt();

String _n(dynamic v, [int dp = 1]) {
  if (v == null) return '-';
  final d = (v as num).toDouble();
  return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(dp);
}

String _naira(num v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return 'NGN $b';
}

String _ord(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  const e = ['th', 'st', 'nd', 'rd', 'th', 'th', 'th', 'th', 'th', 'th'];
  return '$n${e[n % 10]}';
}

void _say(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

/// Asks the server for the PDF and lets the user save it. Returns an error text, or null when fine.
Future<String?> _savePdf(WidgetRef ref, Map<String, dynamic> body, String dialogTitle) async {
  try {
    final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'report-cards/pdf', body: body) as Map);
    final saved = await saveDownload(
      dialogTitle: dialogTitle,
      fileName: '${d['filename']}',
      allowedExtensions: const ['pdf'],
      bytes: base64Decode('${d['pdf']}'),
    );
    return saved == null ? 'Not saved.' : null;
  } on ApiException catch (e) {
    return e.message;
  } catch (_) {
    return 'The report card could not be made. Check your connection.';
  }
}

// ------------------------------------------------------------------ Report settings

class ReportSettingsScreen extends ConsumerStatefulWidget {
  const ReportSettingsScreen({super.key});

  @override
  ConsumerState<ReportSettingsScreen> createState() => _ReportSettingsScreenState();
}

class _ReportSettingsScreenState extends ConsumerState<ReportSettingsScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _sections = [];
  final Map<int, TextEditingController> _fees = {};
  final _days = TextEditingController();
  int? _sid, _tid;
  String? _resumption;
  bool _pos = true, _att = true, _psy = true, _aff = true, _pp = false;
  bool _fee = true, _head = true;
  String _feesPos = 'bottom';
  String _design = 'classic'; // the one highlighted in the picker
  String _savedDesign = 'classic'; // the one the school is using now
  final Map<String, List<Uint8List>> _previews = {}; // rendered pages per design and options
  final Map<String, Uint8List> _pdfBytes = {};
  bool _previewLoading = false;
  String? _previewError;
  int _previewToken = 0;
  List<Map<String, dynamic>> _designs = [];
  bool _configured = true, _loading = true, _saving = false, _sampling = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _days.dispose();
    for (final c in _fees.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({int? sessionId, int? termId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'report-cards/settings', query: {
        if (sessionId != null) 'session_id': sessionId,
        if (termId != null) 'term_id': termId,
      }) as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _sections = _maps(d['sections']);
      _sid = _i(d['session_id']);
      _tid = _i(d['term_id']);
      _configured = d['configured'] == true;
      final s = Map<String, dynamic>.from(d['settings'] as Map);
      _days.text = '${s['days_open']}';
      _resumption = s['resumption_date'] as String?;
      _pos = s['show_position'] == true;
      _att = s['show_attendance'] == true;
      _psy = s['show_psychomotor'] == true;
      _aff = s['show_affective'] == true;
      _pp = s['show_passport'] == true;
      _fee = s['show_fees'] != false;
      _head = s['show_head_comment'] != false;
      _feesPos = s['fees_position'] == 'top' ? 'top' : 'bottom';
      _designs = _maps(d['designs']);
      _design = '${d['design'] ?? 'classic'}';
      _savedDesign = _design;
      for (final c in _fees.values) {
        c.dispose();
      }
      _fees.clear();
      for (final sec in _sections) {
        _fees[_i(sec['id'])] = TextEditingController(text: _n(sec['fee'], 2) == '-' ? '0' : _n(sec['fee'], 2));
      }
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
    if (mounted && _error == null) _loadPreview();
  }

  Future<void> _pickDate() async {
    final init = DateTime.tryParse(_resumption ?? '') ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d != null) {
      setState(() => _resumption = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
    }
  }

  /// A sample report sheet in the chosen design with the current choices, saved as a PDF to open.
  Future<void> _sample() async {
    setState(() => _sampling = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'report-cards/design/preview', query: {
        'design': _design, 'fees': _fee ? 1 : 0, 'head': _head ? 1 : 0, 'pos': _feesPos, 'att': _att ? 1 : 0,
      }) as Map);
      final saved = await saveDownload(
        dialogTitle: 'Save sample report sheet',
        fileName: '${d['filename']}',
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null && mounted) _say(context, 'Not saved.');
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not make the sample. Check your connection.');
    }
    if (mounted) setState(() => _sampling = false);
  }

  String get _previewKeyNow => '$_design|${_fee ? 1 : 0}|${_head ? 1 : 0}|$_feesPos|${_att ? 1 : 0}';

  static const Map<String, List<Color>> _swatches = {
    'classic': [Color(0xFF4A6BFF), Color(0xFF323232)],
    'modern': [Color(0xFF0A9B6E), Color(0xFFE6F4EF)],
    'formal': [Color(0xFF282828), Color(0xFFEBEBEB)],
    'compact': [Color(0xFFE1E1E1), Color(0xFF787878)],
    'performance': [Color(0xFF0A9B6E), Color(0xFFA5AAB4)],
    'royal': [Color(0xFF182A5C), Color(0xFFC49626)],
  };

  /// Downloads the sample for the highlighted design and draws its pages inside the app. Results are kept, so going
  /// back to a design already seen is instant. A newer tap cancels an older one still loading.
  Future<void> _loadPreview() async {
    final key = _previewKeyNow;
    if (_previews.containsKey(key)) {
      setState(() {
        _previewError = null;
        _previewLoading = false;
      });
      return;
    }
    final token = ++_previewToken;
    setState(() {
      _previewLoading = true;
      _previewError = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'report-cards/design/preview', query: {
        'design': _design, 'fees': _fee ? 1 : 0, 'head': _head ? 1 : 0, 'pos': _feesPos, 'att': _att ? 1 : 0,
      }) as Map);
      final bytes = base64Decode('${d['pdf']}');
      final doc = await PdfDocument.openData(bytes);
      final pages = <Uint8List>[];
      try {
        for (var i = 1; i <= doc.pagesCount && i <= 3; i++) {
          final page = await doc.getPage(i);
          final img = await page.render(width: page.width * 2, height: page.height * 2, format: PdfPageImageFormat.png, backgroundColor: '#FFFFFF');
          await page.close();
          if (img != null) pages.add(img.bytes);
        }
      } finally {
        await doc.close();
      }
      if (pages.isEmpty) throw 'empty';
      _previews[key] = pages;
      _pdfBytes[key] = bytes;
    } on ApiException catch (e) {
      if (token == _previewToken) _previewError = e.message;
    } catch (_) {
      if (token == _previewToken) _previewError = 'Could not show the preview. Use "Save the sample PDF" below instead.';
    }
    if (mounted && token == _previewToken) setState(() => _previewLoading = false);
  }

  void _pickDesign(String key) {
    setState(() => _design = key);
    _loadPreview();
  }

  void _openFull(List<Uint8List> pages) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Sample report sheet')),
        body: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: ListView(children: [for (final b in pages) Image.memory(b, fit: BoxFit.fitWidth)]),
        ),
      ),
    ));
  }

  Widget _designPicker(TextTheme t) {
    final cs = Theme.of(context).colorScheme;
    final pages = _previews[_previewKeyNow];
    final name = '${_designs.firstWhere((d) => '${d['key']}' == _design, orElse: () => <String, dynamic>{'name': _design})['name']}';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Report sheet design', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text('Tap a design to see a real sample made with your school logo and colour.', style: t.bodySmall),
      const SizedBox(height: 8),
      LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final d in _designs)
            SizedBox(
              width: w,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _pickDesign('${d['key']}'),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: _design == '${d['key']}' ? cs.primary.withValues(alpha: 0.06) : null,
                    border: Border.all(color: _design == '${d['key']}' ? cs.primary : Theme.of(context).dividerColor, width: _design == '${d['key']}' ? 2.5 : 1),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient: LinearGradient(colors: _swatches['${d['key']}'] ?? [cs.primary, cs.secondary]),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: Text('${d['name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                      if ('${d['key']}' == _savedDesign)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.green.shade100, borderRadius: BorderRadius.circular(20)),
                          child: Text('In use', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.green.shade800)),
                        ),
                    ]),
                    const SizedBox(height: 4),
                    Text('${d['desc']}', style: t.bodySmall, maxLines: 4, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ),
            ),
        ]);
      }),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: Text('Preview: $name', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
        IconButton(
          tooltip: 'Refresh preview',
          onPressed: _previewLoading
              ? null
              : () {
                  _previews.remove(_previewKeyNow);
                  _pdfBytes.remove(_previewKeyNow);
                  _loadPreview();
                },
          icon: const Icon(Icons.refresh),
        ),
      ]),
      Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 220),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.primary, width: 2),
        ),
        child: _previewLoading
            ? const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            : _previewError != null
                ? Padding(padding: const EdgeInsets.all(16), child: Text(_previewError!))
                : pages == null
                    ? Padding(padding: const EdgeInsets.all(16), child: Center(child: FilledButton(onPressed: _loadPreview, child: const Text('Show preview'))))
                    : GestureDetector(
                        onTap: () => _openFull(pages),
                        child: Column(children: [
                          for (final b in pages)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(blurRadius: 4, color: Colors.black26)]),
                              child: Image.memory(b, fit: BoxFit.fitWidth, width: double.infinity),
                            ),
                          Text('Tap to enlarge and zoom', style: t.bodySmall),
                        ]),
                      ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: _saving || (_design == _savedDesign && _configured) ? null : _save,
            icon: const Icon(Icons.check),
            label: Text(_design == _savedDesign ? '$name is in use' : 'Use $name design'),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: _sampling ? null : _sample,
          icon: _sampling ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Save PDF'),
        ),
      ]),
    ]);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _ctrl.authed('POST', 'report-cards/settings/save', body: {
        'session_id': _sid,
        'term_id': _tid,
        'days_open': int.tryParse(_days.text.trim()) ?? 0,
        'resumption_date': _resumption ?? '',
        'show_position': _pos,
        'show_attendance': _att,
        'show_psychomotor': _psy,
        'show_affective': _aff,
        'show_passport': _pp,
        'show_fees': _fee,
        'show_head_comment': _head,
        'fees_position': _feesPos,
        'design': _design,
        'section_fees': {for (final e in _fees.entries) '${e.key}': double.tryParse(e.value.text.trim().replaceAll(',', '')) ?? 0},
      });
      _configured = true;
      _savedDesign = _design;
      if (mounted) _say(context, 'Report settings saved.');
    } on ApiException catch (e) {
      if (mounted) _say(context, e.message);
    } catch (_) {
      if (mounted) _say(context, 'Could not save. Check your connection.');
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Report settings')),
      body: RefreshIndicator(
        onRefresh: () => _load(sessionId: _sid, termId: _tid),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_error != null) ErrorBox(_error!),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _error == null) ...[
            PickField<int>(
              value: _sid,
              decoration: const InputDecoration(labelText: 'Session'),
              items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
              onChanged: (v) => _load(sessionId: v),
            ),
            const SizedBox(height: 10),
            PickField<int>(
              value: _tid,
              decoration: const InputDecoration(labelText: 'Term'),
              items: [for (final s in _terms) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
              onChanged: (v) => _load(sessionId: _sid, termId: v),
            ),
            const SizedBox(height: 12),
            if (!_configured) const ErrorBox('Not set for this term yet. Fill this in and save before printing report cards.'),
            if (!_configured) const SizedBox(height: 12),
            TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Days school open', helperText: 'Used when the term dates cannot give the number')),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Resumption date'),
              subtitle: Text(_resumption ?? 'Not set'),
              trailing: const Icon(Icons.calendar_today),
              onTap: _pickDate,
            ),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show position'), value: _pos, onChanged: (v) => setState(() => _pos = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show attendance'), value: _att, onChanged: (v) => setState(() => _att = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show practical skills'), value: _psy, onChanged: (v) => setState(() => _psy = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show character traits'), value: _aff, onChanged: (v) => setState(() => _aff = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show passport photo'), value: _pp, onChanged: (v) => setState(() => _pp = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text("Show head teacher's / principal's remark"), value: _head, onChanged: (v) => setState(() => _head = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show next term fees'), value: _fee, onChanged: (v) => setState(() => _fee = v)),
            const SizedBox(height: 6),
            PickField<String>(
              value: _feesPos,
              decoration: const InputDecoration(labelText: 'Fees and resumption line', helperText: 'Signatures are always the last thing on the page'),
              items: const [
                DropdownMenuItem(value: 'bottom', child: Text('At the bottom, above the signatures')),
                DropdownMenuItem(value: 'top', child: Text('At the top, under the student details')),
              ],
              onChanged: (v) => setState(() => _feesPos = v ?? 'bottom'),
            ),
            const SizedBox(height: 16),
            _designPicker(t),
            const SizedBox(height: 16),
            Text('Next term fees by section', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (_sections.isEmpty) const Text('No sections have been set up yet.'),
            for (final s in _sections)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(controller: _fees[_i(s['id'])], keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: '${s['name']}', prefixText: 'NGN ')),
              ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save settings')),
          ],
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Generate report cards

class ReportCardsScreen extends ConsumerStatefulWidget {
  const ReportCardsScreen({super.key});

  @override
  ConsumerState<ReportCardsScreen> createState() => _ReportCardsScreenState();
}

class _ReportCardsScreenState extends ConsumerState<ReportCardsScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _classes = [], _students = [];
  int? _sid, _tid, _cid;
  Map<String, dynamic>? _info;
  bool _exclude = false;
  final _mock = TextEditingController();
  bool _loading = true, _loadingClass = false, _busy = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _mock.dispose();
    super.dispose();
  }

  Future<void> _init({int? sessionId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'results/options', query: {'feature': 'broadsheet', if (sessionId != null) 'session_id': sessionId}) as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _classes = _maps(d['classes']);
      _sid = _i(d['session_id']);
      if (_tid == null || !_terms.any((t) => _i(t['id']) == _tid)) {
        final cur = _i((d['current'] as Map)['term_id']);
        _tid = _terms.any((t) => _i(t['id']) == cur) ? cur : (_terms.isNotEmpty ? _i(_terms.first['id']) : null);
      }
      if (_cid != null) await _fetch();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetch() async {
    if (_cid == null) return;
    setState(() => _loadingClass = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'report-cards/overview', query: {'session_id': _sid, 'term_id': _tid, 'class_id': _cid}) as Map);
      _info = d;
      _students = _maps(d['students']);
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loadingClass = false);
  }

  Map<String, dynamic> _body({int? studentId}) => {
        'session_id': _sid,
        'term_id': _tid,
        'class_id': _cid,
        if (studentId != null) 'student_id': studentId,
        'exclude_zero_scores': _exclude,
        'mock_class_size': int.tryParse(_mock.text.trim()) ?? 0,
      };

  Future<void> _printClass() async {
    setState(() => _busy = true);
    final err = await _savePdf(ref, _body(), 'Save report cards');
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) _say(context, err);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final problem = _info?['problem'] as String?;
    return Scaffold(
      appBar: AppBar(title: const Text('Report sheets'), actions: [
        IconButton(
          tooltip: 'Report settings',
          icon: const Icon(Icons.tune),
          onPressed: () async {
            await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReportSettingsScreen()));
            _fetch();
          },
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: () => _init(sessionId: _sid),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          PickField<int>(
            value: _sid,
            decoration: const InputDecoration(labelText: 'Session'),
            items: [for (final s in _sessions) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
            onChanged: (v) {
              _tid = null;
              _info = null;
              _students = [];
              _init(sessionId: v);
            },
          ),
          const SizedBox(height: 10),
          PickField<int>(
            value: _tid,
            decoration: const InputDecoration(labelText: 'Term'),
            items: [for (final s in _terms) DropdownMenuItem(value: _i(s['id']), child: Text('${s['name']}'))],
            onChanged: (v) {
              setState(() {
                _tid = v;
                _info = null;
                _students = [];
              });
              _fetch();
            },
          ),
          const SizedBox(height: 10),
          PickField<int>(
            value: _cid,
            decoration: const InputDecoration(labelText: 'Class'),
            items: [for (final c in _classes) DropdownMenuItem(value: _i(c['id']), child: Text('${c['name']}'))],
            onChanged: (v) {
              setState(() {
                _cid = v;
                _info = null;
                _students = [];
              });
              _fetch();
            },
          ),
          const SizedBox(height: 12),
          if (_error != null) ErrorBox(_error!),
          if (_loading || _loadingClass) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_loading && !_loadingClass && _cid == null && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Choose a session, term and class.'))),
          if (problem != null) ...[
            ErrorBox(problem),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReportSettingsScreen()));
                _fetch();
              },
              icon: const Icon(Icons.tune),
              label: const Text('Open report settings'),
            ),
          ],
          if (_info != null && !_loadingClass) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${(_info!['class'] as Map)['name']}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('${_students.length} students · ${_info!['subject_count']} subjects'),
                  if (_info!['show_fees'] != false) Text('Next term fee: ${_naira(_info!['next_term_fee'] as num)}'),
                  Text('Resumption: ${_info!['resumption_date'] ?? 'Not set'}'),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            if (problem == null) ...[
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Leave out students with no scores'), value: _exclude, onChanged: (v) => setState(() => _exclude = v)),
              TextField(
                controller: _mock,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Extra students to add to the class size (optional)', helperText: 'Only changes the "out of" number shown next to positions'),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _busy || _students.isEmpty ? null : _printClass,
                icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.picture_as_pdf),
                label: const Text('Save report cards for the whole class (PDF)'),
              ),
              const SizedBox(height: 12),
            ],
            if (_students.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('No students in this class for this session.'))),
            for (final s in _students)
              Card(
                child: ListTile(
                  onTap: problem != null
                      ? null
                      : () => Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => ReportCardPreviewScreen(sessionId: _sid!, termId: _tid!, classId: _cid!, studentId: _i(s['id']), exclude: _exclude, mock: int.tryParse(_mock.text.trim()) ?? 0),
                          )),
                  title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(s['has_scores'] == true ? 'Total ${_n(s['total'])} · Average ${_n(s['average'], 2)}' : 'No scores'),
                  trailing: s['position'] != null && s['has_scores'] == true ? Text(_ord(_i(s['position'])), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)) : null,
                ),
              ),
          ],
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ One report card

class ReportCardPreviewScreen extends ConsumerStatefulWidget {
  final int sessionId, termId, classId, studentId, mock;
  final bool exclude;
  const ReportCardPreviewScreen({super.key, required this.sessionId, required this.termId, required this.classId, required this.studentId, this.exclude = false, this.mock = 0});

  @override
  ConsumerState<ReportCardPreviewScreen> createState() => _ReportCardPreviewScreenState();
}

class _ReportCardPreviewScreenState extends ConsumerState<ReportCardPreviewScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true, _busy = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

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
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'report-cards/student', query: {
        'session_id': widget.sessionId,
        'term_id': widget.termId,
        'class_id': widget.classId,
        'student_id': widget.studentId,
      }) as Map);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pdf() async {
    setState(() => _busy = true);
    final err = await _savePdf(ref, {'session_id': widget.sessionId, 'term_id': widget.termId, 'class_id': widget.classId, 'student_id': widget.studentId, 'mock_class_size': widget.mock}, 'Save report card');
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) _say(context, err);
  }

  Widget _ratings(BuildContext context, String title, List<Map<String, dynamic>> items) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          if (items.isEmpty) const Text('No ratings entered.'),
          for (final b in items) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [Expanded(child: Text('${b['name']}')), Text('${b['rating']}', style: const TextStyle(fontWeight: FontWeight.w700))])),
          const SizedBox(height: 4),
          Text('5 Excellent, 4 Very good, 3 Good, 2 Fair, 1 Poor', style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }

  Color _gradeColor(String? g) {
    switch (g) {
      case 'A':
        return const Color(0xFF008000);
      case 'B':
        return const Color(0xFF0000FF);
      case 'C':
        return const Color(0xFFFFA500);
      case 'D':
        return const Color(0xFF646400);
      case 'F':
        return const Color(0xFFC80000);
    }
    return Colors.grey;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final d = _d;
    final usesCa2 = d != null && (d['limits'] as Map)['uses_ca2'] == true;
    return Scaffold(
      appBar: AppBar(title: Text(d == null ? 'Report card' : '${(d['student'] as Map)['name']}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_error != null) ErrorBox(_error!),
        if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (d != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${d['term']} term, ${d['session']}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text('${(d['student'] as Map)['name']} · ${(d['student'] as Map)['reg_number'] ?? 'No reg number'}'),
                Text('Class: ${d['class']}'),
                if (d['attendance'] != null) Text('Attendance: ${(d['attendance'] as Map)['present']} of ${(d['attendance'] as Map)['days_open']} days'),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 16,
              columns: [
                const DataColumn(label: Text('Subject')),
                DataColumn(label: Text(usesCa2 ? 'CA1' : 'CA'), numeric: true),
                if (usesCa2) const DataColumn(label: Text('CA2'), numeric: true),
                const DataColumn(label: Text('Exam'), numeric: true),
                DataColumn(label: Text('Total (${_n(d['total_obtainable'])})'), numeric: true),
                const DataColumn(label: Text('Grade')),
              ],
              rows: [
                for (final r in _maps(d['rows']))
                  DataRow(cells: [
                    DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: Text('${r['subject']}', overflow: TextOverflow.ellipsis))),
                    DataCell(Text(_n(r['ca1']))),
                    if (usesCa2) DataCell(Text(_n(r['ca2']))),
                    DataCell(Text(_n(r['exam']))),
                    DataCell(Text(_n(r['total']), style: const TextStyle(fontWeight: FontWeight.w800))),
                    DataCell(Text(r['grade'] == null ? '-' : '${r['grade']}', style: TextStyle(fontWeight: FontWeight.w800, color: _gradeColor(r['grade'] as String?)))),
                  ]),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'Total ${_n(d['total'])} · Average ${_n(d['average'], 2)}${d['position'] != null ? ' · Position ${_ord(_i(d['position']))} out of ${(_i(d['class_size']) + widget.mock)}' : ''}',
                style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          if (d['affective'] != null) _ratings(context, 'Character traits', _maps(d['affective'])),
          if (d['psychomotor'] != null) _ratings(context, 'Practical skills', _maps(d['psychomotor'])),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text("Teacher's remark", style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                Text('${d['teacher_remark']}'),
                const SizedBox(height: 8),
                if (d['show_head_comment'] != false) ...[
                  Text('${d['head_title']} remark', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const Text('Satisfactory result. Please keep the flag flying.'),
                  const SizedBox(height: 8),
                ],
                if (d['show_fees'] != false) Text('Next term fees: ${_naira(d['next_term_fee'] as num)}'),
                Text('Resumption: ${d['resumption_date'] ?? 'To be announced'}'),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _pdf,
            icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.picture_as_pdf),
            label: const Text('Save as PDF'),
          ),
        ],
      ]),
    );
  }
}
