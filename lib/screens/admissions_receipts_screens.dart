import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'receipt_screen.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

Widget _arHeader(BuildContext context, String title, String subtitle) {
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
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
        ]),
      ),
    ),
  );
}

/// Admission levies paid by new students in one term (the website's Track Admissions page).
class TrackAdmissionsScreen extends ConsumerStatefulWidget {
  const TrackAdmissionsScreen({super.key});

  @override
  ConsumerState<TrackAdmissionsScreen> createState() => _TrackAdmissionsScreenState();
}

class _TrackAdmissionsScreenState extends ConsumerState<TrackAdmissionsScreen> {
  List<Map<String, dynamic>> _sessions = [], _terms = [], _rows = [];
  int? _sessionId, _termId;
  num _total = 0;
  bool _loading = true;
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
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'fees/admissions',
          query: {if (_sessionId != null) 'session_id': _sessionId, if (_termId != null) 'term_id': _termId}) as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _sessionId = (d['session_id'] as num?)?.toInt();
      _termId = (d['term_id'] as num?)?.toInt();
      _rows = _maps(d['records']);
      _total = (d['total_revenue'] as num?) ?? 0;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _arHeader(context, 'Track admissions', 'Levies paid by new students, every payment except the school fee.'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
              PickCard<int?>(
                label: 'Session',
                icon: Icons.event_note_outlined,
                value: _sessionId,
                items: [for (final s in _sessions) DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
                onChanged: (v) {
                  _sessionId = v;
                  _termId = null; // the terms belong to the session, so the server picks the right one
                  _load();
                },
              ),
              const SizedBox(height: 10),
              PickCard<int?>(
                label: 'Term',
                icon: Icons.calendar_view_week_outlined,
                value: _termId,
                items: [for (final s in _terms) DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
                onChanged: (v) {
                  _termId = v;
                  _load();
                },
              ),
              const SizedBox(height: 14),
              if (_error != null) ErrorBox(_error!),
              if (_loading)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
              else ...[
                Row(children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.account_balance_wallet_outlined, color: Colors.green, size: 24),
                    const SizedBox(height: 8),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(naira(_total), style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: Colors.green))),
                    Text('Levies collected', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
              ),
                  const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.groups_outlined, color: cs.primary, size: 24),
                    const SizedBox(height: 8),
                    FittedBox(fit: BoxFit.scaleDown, child: Text('${_rows.length}', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: cs.primary))),
                    Text('Payments', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
              ),
                ]),
                const SizedBox(height: 14),
                if (_rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No admission levies in this term.'))),
                for (final r in _rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: r['receipt_number'] == null
                            ? null
                            : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(number: (r['receipt_number'] as num).toInt()))),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                          ),
                          child: Row(children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: cs.primary.withValues(alpha: 0.12),
                              child: Text(_ini('${r['student_name']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${r['student_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                                const SizedBox(height: 2),
                                Text('${r['class_name']}  ·  ${r['date']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                if (r['receipt_number'] != null)
                                  Text('Receipt ${r['receipt_number']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                              ]),
                            ),
                            const SizedBox(width: 8),
                            Text(naira(r['levies_amount'] as num), style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Printable pre-numbered receipts to fill in by hand (the website's Manual Receipt Generator).
class ManualReceiptsScreen extends ConsumerStatefulWidget {
  const ManualReceiptsScreen({super.key});

  @override
  ConsumerState<ManualReceiptsScreen> createState() => _ManualReceiptsScreenState();
}

class _ManualReceiptsScreenState extends ConsumerState<ManualReceiptsScreen> {
  final _nursery = TextEditingController();
  final _primary = TextEditingController();
  final _jss = TextEditingController();
  final _total = TextEditingController(text: '20');
  final _start = TextEditingController(text: '1');
  int _perPage = 3;
  bool _auto = true;
  String? _busyKind;
  String? _error;

  @override
  void dispose() {
    for (final c in [_nursery, _primary, _jss, _total, _start]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _make(String kind) async {
    final total = int.tryParse(_total.text.trim()) ?? 0;
    final start = int.tryParse(_start.text.trim()) ?? 0;
    if (total < 1 || total > 500) {
      setState(() => _error = 'Enter a number of receipts from 1 to 500.');
      return;
    }
    if (_auto && start < 1) {
      setState(() => _error = 'Enter the starting receipt number.');
      return;
    }
    setState(() {
      _busyKind = kind;
      _error = null;
    });
    String? err;
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'fees/receipts/manual/pdf', query: {
        'kind': kind,
        'total': total,
        'start': _auto ? start : 1,
        'auto': _auto ? 1 : 0,
        'per_page': _perPage,
        'nursery_amount': int.tryParse(_nursery.text.trim()) ?? 0,
        'primary_amount': int.tryParse(_primary.text.trim()) ?? 0,
        'jss_amount': int.tryParse(_jss.text.trim()) ?? 0,
      }) as Map);
      final saved = await saveDownload(
        dialogTitle: 'Save receipts',
        fileName: '${d['filename']}',
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The PDF could not be made. Check your connection.';
    }
    if (mounted) {
      setState(() {
        _busyKind = null;
        _error = err;
      });
    }
  }

  Widget _field(ColorScheme cs, IconData icon, String label, TextEditingController c, {String? prefix, bool optional = false}) => Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: cs.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              if (optional) TextSpan(text: ' (optional)', style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
            ])),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 104,
            child: TextField(
              controller: c,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(prefixText: prefix, isDense: true, hintText: '0', contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11)),
            ),
          ),
        ]),
      );

  Widget _button(String kind, String label, IconData icon) {
    final busy = _busyKind == kind;
    return FilledButton.icon(
      onPressed: _busyKind != null ? null : () => _make(kind),
      icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon),
      label: Text(busy ? 'Making PDF...' : label),
    );
  }

  Widget _sectionButton(String kind, String label) {
    final busy = _busyKind == kind;
    return Expanded(
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 6)),
        onPressed: _busyKind != null ? null : () => _make(kind),
        child: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Text(label, maxLines: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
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
                const Expanded(child: Text('Manual Receipts', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
              ]),
            ),
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
            Row(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
                child: Icon(Icons.receipt_long_outlined, color: cs.primary, size: 30),
              ),
              const SizedBox(width: 14),
              const Expanded(child: Text('Print numbered receipt books to fill in by hand. Set fee amounts per section.', style: TextStyle(fontSize: 13.5, height: 1.35))),
            ]),
            const SizedBox(height: 16),
            _field(cs, Icons.functions, 'Nursery fees amount', _nursery, prefix: '\u20A6 ', optional: true),
            _field(cs, Icons.functions, 'Primary fees amount', _primary, prefix: '\u20A6 ', optional: true),
            _field(cs, Icons.functions, 'JSS fees amount', _jss, prefix: '\u20A6 ', optional: true),
            const SizedBox(height: 4),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: TextField(
                  controller: _total,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Total number of receipts', prefixIcon: Icon(Icons.layers_outlined)),
                ),
              ),
              if (_auto) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _start,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Starting number', prefixIcon: Icon(Icons.tag)),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 12),
            PickCard<int>(
              value: _perPage,
              label: 'Receipt rows per A4 page',
              icon: Icons.view_agenda_outlined,
              items: [for (final n in [1, 2, 3, 4]) DropdownMenuItem<int>(value: n, child: Text(n == 1 ? '1 (two receipts per row)' : '$n (two receipts per row)'))],
              onChanged: (v) => setState(() => _perPage = v ?? 3),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: Row(children: [
                Icon(Icons.description_outlined, color: cs.primary),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Print receipt numbers', style: TextStyle(fontWeight: FontWeight.w800)),
                    Text('Turn off to leave the number blank', style: TextStyle(fontSize: 12)),
                  ]),
                ),
                Switch(value: _auto, onChanged: (v) => setState(() => _auto = v)),
              ]),
            ),
            const SizedBox(height: 16),
            if (_error != null) ErrorBox(_error!),
            _button('blank', 'Generate Blank Receipts (PDF)', Icons.picture_as_pdf_outlined),
            const SizedBox(height: 14),
            Text('Or print for one section', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            Row(children: [
              _sectionButton('nursery', 'Nursery PDF'),
              const SizedBox(width: 8),
              _sectionButton('primary', 'Primary PDF'),
              const SizedBox(width: 8),
              _sectionButton('jss', 'JSS PDF'),
            ]),
          ]),
        ),
      ]),
    );
  }
}
