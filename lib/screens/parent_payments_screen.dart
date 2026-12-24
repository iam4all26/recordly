import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/downloads.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'rk_kit.dart' show RkHeader, RkCard, RkPill, RkTile, RkEmpty, RkPillTabs;
import 'widgets.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// Payment history of the parent's children (website parent/payment_history.php).
class ParentPaymentsScreen extends ConsumerStatefulWidget {
  final int studentId; // 0 = all children
  const ParentPaymentsScreen({super.key, this.studentId = 0});

  @override
  ConsumerState<ParentPaymentsScreen> createState() => _ParentPaymentsScreenState();
}

class _ParentPaymentsScreenState extends ConsumerState<ParentPaymentsScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  String? _error;
  late int _student = widget.studentId;
  int _session = 0;
  int _term = 0;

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
      _d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'parent/payments', query: {
        if (_student > 0) 'student_id': '$_student',
        if (_session > 0) 'session_id': '$_session',
        if (_term > 0) 'term_id': '$_term',
      }) as Map);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> _list(String k) => (_d?[k] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Future<void> _receipt(Map<String, dynamic> p) async {
    final m = ScaffoldMessenger.of(context);
    String? err;
    try {
      final d = await _ctrl.authed('GET', 'parent/receipt/pdf', query: {'number': '${p['receipt_number']}'}) as Map;
      final saved = await saveDownload(
        dialogTitle: 'Save receipt',
        fileName: '${d['filename']}',
        allowedExtensions: const ['pdf'],
        bytes: base64Decode('${d['pdf']}'),
      );
      if (saved == null) err = 'Not saved.';
    } on ApiException catch (e) {
      err = e.message;
    } catch (_) {
      err = 'The receipt could not be opened. Check your connection.';
    }
    if (err != null) {
      m
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Color _statusColor(String s, ColorScheme cs) {
    switch (s) {
      case 'paid':
      case 'scholarship':
        return Colors.green;
      case 'partial':
        return Colors.orange;
      default:
        return cs.outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final students = _list('students');
    final sessions = _list('sessions');
    final terms = _list('terms');
    final payments = _list('payments');
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          const RkHeader('Payment history', subtitle: 'Payments made for your children'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (students.length > 1) ...[
                RkPillTabs(
                  labels: ['All', ...students.map((s) => '${s['name']}'.split(' ').first)],
                  index: _student == 0 ? 0 : (students.indexWhere((s) => _n(s["id"]).toInt() == _student) + 1).clamp(0, students.length).toInt(),
                  onChanged: (i) {
                    _student = i == 0 ? 0 : _n(students[i - 1]['id']).toInt();
                    _load();
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (sessions.isNotEmpty)
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _session,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Session', border: OutlineInputBorder(), isDense: true),
                      items: [
                        const DropdownMenuItem(value: 0, child: Text('All sessions')),
                        for (final s in sessions) DropdownMenuItem(value: _n(s['id']).toInt(), child: Text('${s['name']}')),
                      ],
                      onChanged: (v) {
                        _session = v ?? 0;
                        _term = 0;
                        _load();
                      },
                    ),
                  ),
                  if (_session > 0 && terms.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: terms.any((x) => _n(x['id']).toInt() == _term) ? _term : 0,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Term', border: OutlineInputBorder(), isDense: true),
                        items: [
                          const DropdownMenuItem(value: 0, child: Text('All terms')),
                          for (final s in terms) DropdownMenuItem(value: _n(s['id']).toInt(), child: Text('${s['name']}')),
                        ],
                        onChanged: (v) {
                          _term = v ?? 0;
                          _load();
                        },
                      ),
                    ),
                  ],
                ]),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                ErrorBox(_error!)
              else ...[
                RkCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Row(children: [
                    const RkTile(Icons.payments),
                    const SizedBox(width: 12),
                    Expanded(child: Text('Total paid', style: t.bodyMedium)),
                    Text(naira(_n(_d?['total'])), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                ),
                if (payments.isEmpty) const RkEmpty('No payments found.', icon: Icons.receipt_long),
                for (final p in payments)
                  RkCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text('${p['student_name']}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                        RkPill('${p['status']}'.isEmpty ? 'recorded' : '${p['status']}', _statusColor('${p['status']}', cs)),
                      ]),
                      const SizedBox(height: 4),
                      Text('${p['term']}  |  ${p['session']}${'${p['class_name']}'.isNotEmpty ? '  |  ${p['class_name']}' : ''}',
                          style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      const SizedBox(height: 8),
                      Row(children: [
                        Text(naira(_n(p['amount'])), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                        const Spacer(),
                        Text('${p['date']}'.split(' ').first, style: t.bodySmall),
                      ]),
                      if ('${p['receipt_number']}'.isNotEmpty)
                        Row(children: [
                          Expanded(child: Text('Receipt ${p['receipt_number']}', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant))),
                          TextButton.icon(
                            onPressed: () => _receipt(p),
                            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                            label: const Text('Receipt'),
                          ),
                        ]),
                    ]),
                  ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
