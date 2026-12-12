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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Track admissions')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
          Text('Levies paid by new students: every payment except the school fee, for the term you choose.', style: t.bodyMedium),
          const SizedBox(height: 12),
          PickField<int?>(
            value: _sessionId,
            decoration: const InputDecoration(labelText: 'Session'),
            items: [for (final s in _sessions) DropdownMenuItem<int?>(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
            onChanged: (v) {
              _sessionId = v;
              _termId = null; // the terms belong to the session, so the server picks the right one
              _load();
            },
          ),
          const SizedBox(height: 12),
          PickField<int?>(
            value: _termId,
            decoration: const InputDecoration(labelText: 'Term'),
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
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      AccentIcon(Icons.account_balance, color: accentAt(0), size: 34),
                      const SizedBox(height: 8),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(naira(_total), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                      Text('Levies collected', style: t.bodySmall),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      AccentIcon(Icons.groups, color: accentAt(1), size: 34),
                      const SizedBox(height: 8),
                      Text('${_rows.length}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      Text('Payments', style: t.bodySmall),
                    ]),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            if (_rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No admission levies in this term.'))),
            for (final r in _rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    title: Text('${r['student_name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      '${r['class_name']}',
                      '${r['date']}',
                      if (r['receipt_number'] != null) 'Receipt ${r['receipt_number']}',
                    ].join('  |  ')),
                    trailing: Text(naira(r['levies_amount'] as num), style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
                    onTap: r['receipt_number'] == null
                        ? null
                        : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(number: (r['receipt_number'] as num).toInt()))),
                  ),
                ),
              ),
          ],
        ]),
      ),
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

  Widget _amount(String label, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label, helperText: 'Optional. Printed as the amount in words.'),
        ),
      );

  Widget _button(String kind, String label, IconData icon) {
    final busy = _busyKind == kind;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FilledButton.icon(
        onPressed: _busyKind != null ? null : () => _make(kind),
        icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon),
        label: Text(busy ? 'Making PDF...' : label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Manual receipts')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Print numbered receipt books to fill in by hand. Put an amount for a section to have it printed on every receipt.', style: t.bodyMedium),
        const SizedBox(height: 14),
        _amount('Nursery fees amount', _nursery),
        _amount('Primary fees amount', _primary),
        _amount('JSS fees amount', _jss),
        TextField(
          controller: _total,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Total number of receipts'),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Print receipt numbers'),
          subtitle: const Text('Turn off to leave the number blank for writing by hand.'),
          value: _auto,
          onChanged: (v) => setState(() => _auto = v),
        ),
        if (_auto) ...[
          TextField(
            controller: _start,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Starting receipt number'),
          ),
          const SizedBox(height: 12),
        ],
        PickField<int>(
          value: _perPage,
          decoration: const InputDecoration(labelText: 'Receipt rows per A4 page (two receipts per row)'),
          items: [for (final n in [1, 2, 3, 4]) DropdownMenuItem<int>(value: n, child: Text('$n'))],
          onChanged: (v) => setState(() => _perPage = v ?? 3),
        ),
        const SizedBox(height: 16),
        if (_error != null) ErrorBox(_error!),
        _button('blank', 'Blank receipts PDF', Icons.receipt_long),
        _button('nursery', 'Nursery PDF', Icons.child_care),
        _button('primary', 'Primary PDF', Icons.school),
        _button('jss', 'JSS PDF', Icons.menu_book),
      ]),
    );
  }
}
