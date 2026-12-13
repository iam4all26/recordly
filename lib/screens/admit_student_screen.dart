import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'receipt_screen.dart';
import 'widgets.dart';

class AdmitStudentScreen extends ConsumerStatefulWidget {
  /// Details from an online application ({name, dob, parent_name, contact, address, class_id}) and its id.
  final Map<String, dynamic>? prefill;
  final int? fromApplication;
  const AdmitStudentScreen({super.key, this.prefill, this.fromApplication});

  @override
  ConsumerState<AdmitStudentScreen> createState() => _AdmitStudentScreenState();
}

class _AdmitStudentScreenState extends ConsumerState<AdmitStudentScreen> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _dob = TextEditingController();
  final _parent = TextEditingController();
  final _phone = TextEditingController();
  final _amount = TextEditingController();
  List<Map<String, dynamic>> _sessions = [], _terms = [], _classes = [];
  int? _sessionId, _termId, _classId;
  bool _scholarship = false;
  List<Map<String, dynamic>> _feeLines = []; // {name, amount}
  final Set<String> _picked = {};
  bool _loading = true, _busy = false, _feesLoading = false;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    final p = widget.prefill;
    if (p != null) {
      _name.text = '${p['name'] ?? ''}';
      _dob.text = '${p['dob'] ?? ''}';
      _parent.text = '${p['parent_name'] ?? ''}';
      _phone.text = '${p['contact'] ?? ''}';
      _address.text = '${p['address'] ?? ''}';
    }
    _init();
  }

  DateTime? _parseDob(String v) {
    final t = v.trim();
    if (t.isEmpty) return null;
    final iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(t);
    if (iso != null) {
      return DateTime.tryParse('${iso[1]}-${iso[2]!.padLeft(2, '0')}-${iso[3]!.padLeft(2, '0')}');
    }
    final dmy = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})').firstMatch(t);
    if (dmy != null) {
      return DateTime.tryParse('${dmy[3]}-${dmy[2]!.padLeft(2, '0')}-${dmy[1]!.padLeft(2, '0')}');
    }
    return null;
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    var initial = _parseDob(_dob.text) ?? DateTime(now.year - 8, now.month, now.day);
    if (initial.isAfter(now)) initial = now;
    if (initial.year < 1990) initial = DateTime(1990, 1, 1);
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1990),
      lastDate: now,
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Date of birth',
    );
    if (d == null) return;
    setState(() {
      _dob.text = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _address, _dob, _parent, _phone, _amount]) {
      c.dispose();
    }
    super.dispose();
  }

  List<Map<String, dynamic>> _maps(dynamic l) =>
      ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  List<Map<String, dynamic>> get _termsOfSession => _terms.where((t) => t['session_id'] == _sessionId).toList();

  Future<void> _init() async {
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'admit/options') as Map);
      _sessions = _maps(d['sessions']);
      _terms = _maps(d['terms']);
      _classes = _maps(d['classes']);
      _sessionId = (d['current_session_id'] as num?)?.toInt();
      _termId = (d['current_term_id'] as num?)?.toInt();
      final pc = (widget.prefill?['class_id'] as num?)?.toInt();
      if (pc != null && _classes.any((c) => (c['id'] as num).toInt() == pc)) {
        _classId = pc;
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadFees());
      }
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadFees() async {
    if (_classId == null || _termId == null) return;
    setState(() => _feesLoading = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'admit/fees',
          query: {'class_id': _classId, 'term_id': _termId}) as Map);
      final lines = <Map<String, dynamic>>[];
      final fee = (d['school_fee'] as num?) ?? 0;
      if (fee > 0) lines.add({'name': 'School Fee', 'amount': fee});
      for (final l in _maps(d['levies'])) {
        lines.add({'name': l['name'], 'amount': l['amount']});
      }
      _feeLines = lines;
      _picked
        ..clear()
        ..addAll(lines.map((l) => l['name'] as String));
      _syncAmount();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load fees.';
    }
    if (mounted) setState(() => _feesLoading = false);
  }

  void _syncAmount() {
    num t = 0;
    for (final l in _feeLines) {
      if (_picked.contains(l['name'])) t += l['amount'] as num;
    }
    _amount.text = t == 0 ? '' : t.toStringAsFixed(2);
  }

  Future<void> _submit() async {
    final amt = double.tryParse(_amount.text.trim()) ?? 0;
    if (_name.text.trim().isEmpty || _classId == null || _termId == null || _sessionId == null) {
      setState(() => _error = 'Student name, class, term and session are required.');
      return;
    }
    if (!_scholarship && amt <= 0) {
      setState(() => _error = 'Enter the amount paid.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = Map<String, dynamic>.from(await _ctrl.authed('POST', 'admit/create', body: {
        'name': _name.text.trim(),
        'address': _address.text.trim(),
        'dob': _dob.text.trim(),
        'parent_name': _parent.text.trim(),
        'contact': _phone.text.trim(),
        'class_id': _classId,
        'term_id': _termId,
        'session_id': _sessionId,
        if (widget.fromApplication != null) 'from_application': widget.fromApplication,
        'student_type': _scholarship ? 'scholarship' : 'regular',
        'amount_paid': amt,
        'items': _picked.toList(),
      }) as Map);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Student admitted'),
          content: Text('Reg. number: ${r['reg_number']}\nReceipt no.: ${r['receipt_number']}\n\nThe student\'s first password is 123456. The parent\'s first password is their phone number.'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
      if (!mounted) return;
      final receipt = (r['receipt_number'] as num).toInt();
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ReceiptScreen(number: receipt)));
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _section(BuildContext context, String title, IconData icon, Color color, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              AccentIcon(icon, color: color, size: 36),
              const SizedBox(width: 10),
              Text(title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 14),
            ...children,
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = ListView(padding: const EdgeInsets.all(16), children: [
        if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 12)],
        _section(context, 'Student details', Icons.person, accentAt(0), [
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Student full name *')),
          const SizedBox(height: 12),
          TextField(
            controller: _dob,
            readOnly: true,
            onTap: _pickDob,
            decoration: InputDecoration(
              labelText: 'Date of birth',
              hintText: 'Tap to choose',
              prefixIcon: const Icon(Icons.cake_outlined),
              suffixIcon: _dob.text.isEmpty
                  ? const Icon(Icons.calendar_month_outlined)
                  : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _dob.clear())),
            ),
          ),
          const SizedBox(height: 12),
          TextField(controller: _address, decoration: const InputDecoration(labelText: 'Address')),
        ]),
        _section(context, 'Parent or guardian', Icons.family_restroom, accentAt(3), [
          TextField(controller: _parent, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Parent / guardian name')),
          const SizedBox(height: 12),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Parent phone')),
        ]),
        _section(context, 'Class and session', Icons.class_, accentAt(4), [
          PickField<int>(
            value: _sessionId,
            decoration: const InputDecoration(labelText: 'Session *'),
            items: _sessions.map((s) => DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))).toList(),
            onChanged: (v) {
              setState(() {
                _sessionId = v;
                final ts = _termsOfSession;
                _termId = ts.isEmpty ? null : (ts.first['id'] as num).toInt();
              });
              _loadFees();
            },
          ),
          const SizedBox(height: 12),
          PickField<int>(
            value: _termsOfSession.any((t) => t['id'] == _termId) ? _termId : null,
            decoration: const InputDecoration(labelText: 'Term *'),
            items: _termsOfSession.map((t) => DropdownMenuItem(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))).toList(),
            onChanged: (v) {
              setState(() => _termId = v);
              _loadFees();
            },
          ),
          const SizedBox(height: 12),
          PickField<int>(
            value: _classId,
            decoration: const InputDecoration(labelText: 'Class *'),
            items: _classes.map((c) => DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))).toList(),
            onChanged: (v) {
              setState(() => _classId = v);
              _loadFees();
            },
          ),
        ]),
        _section(context, 'Fees and payment', Icons.payments, accentAt(2), [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Scholarship admission'),
            value: _scholarship,
            onChanged: (v) => setState(() => _scholarship = v),
          ),
          if (!_scholarship) ...[
            if (_feesLoading) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
            if (!_feesLoading && _classId != null && _feeLines.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('No fee is set for this class and term. Set it on the website first.'),
              ),
            for (final l in _feeLines)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${l['name']}'),
                secondary: Text(naira(l['amount'] as num)),
                value: _picked.contains(l['name']),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _picked.add(l['name'] as String);
                  } else {
                    _picked.remove(l['name']);
                  }
                  _syncAmount();
                }),
              ),
            const SizedBox(height: 8),
            TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount paid (₦) *')),
          ],
        ]),
        const SizedBox(height: 6),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Admit student'),
        ),
        const SizedBox(height: 16),
      ]);
    }
    return Scaffold(appBar: AppBar(title: const Text('Admit student')), body: body);
  }
}
