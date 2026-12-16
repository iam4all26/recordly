import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'fees_screen.dart' show naira;
import 'settings_widgets.dart';
import 'widgets.dart';

const _kinds = [
  ['late', 'Late arrival', 'per occurrence'],
  ['absent', 'Absenteeism', 'per day'],
  ['misconduct', 'Misconduct', 'per case'],
];

enum PayrollRulesMode { levels, deductions }

/// Salary levels, or the late / absence / misconduct deduction rules. Admin only.
/// [embedded] gives just the body, for use inside another screen's tab.
class SettingsPayrollScreen extends ConsumerStatefulWidget {
  final PayrollRulesMode mode;
  final bool embedded;
  const SettingsPayrollScreen({super.key, this.mode = PayrollRulesMode.deductions, this.embedded = false});

  @override
  ConsumerState<SettingsPayrollScreen> createState() => _SettingsPayrollScreenState();
}

class _SettingsPayrollScreenState extends ConsumerState<SettingsPayrollScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;

  final Map<String, String> _type = {'late': 'amount', 'absent': 'amount', 'misconduct': 'amount'};
  final Map<String, TextEditingController> _fee = {
    'late': TextEditingController(),
    'absent': TextEditingController(),
    'misconduct': TextEditingController(),
  };
  String _original = '';
  String _cutoff = '08:15';
  List<Map<String, dynamic>> _levels = [];

  @override
  void initState() {
    super.initState();
    for (final c in _fee.values) {
      c.addListener(() => setState(() {}));
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in _fee.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _asMap(dynamic v) => Map<String, dynamic>.from(v as Map);

  String _snapshot() => jsonEncode({
        for (final k in _type.keys) k: [_type[k], double.tryParse(_fee[k]!.text.trim()) ?? -1],
      });

  bool get _dirty => !_loading && _snapshot() != _original;

  String _num(num n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);

  void _apply(dynamic d) {
    final m = _asMap(d);
    final ded = _asMap(m['deductions']);
    for (final k in _type.keys) {
      final one = _asMap(ded[k]);
      _type[k] = (one['type'] ?? 'amount').toString();
      _fee[k]!.text = _num((one['fee'] as num?) ?? 0);
    }
    _cutoff = (m['late_cutoff'] ?? '08:15').toString();
    _levels = ((m['levels'] as List?) ?? const []).map((e) => _asMap(e)).toList();
    _original = _snapshot();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'payroll/rules');
      if (!mounted) return;
      setState(() {
        _apply(d);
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

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<bool> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', path, body: body);
      if (!mounted) return false;
      setState(() {
        _apply(d);
        _busy = false;
      });
      final msg = _asMap(d)['message'];
      if (msg != null) _snack(msg.toString());
      return true;
    } on ApiException catch (e) {
      if (!mounted) return false;
      setState(() => _busy = false);
      _snack(e.message);
      return false;
    }
  }

  String? _problem() {
    for (final k in _kinds) {
      final v = double.tryParse(_fee[k[0]]!.text.trim());
      if (v == null || v < 0) return 'Enter a valid value for ${k[1].toLowerCase()}.';
      if (_type[k[0]] == 'percentage' && v > 100) return 'A percentage cannot be more than 100.';
    }
    return null;
  }

  Future<void> _saveDeductions() async {
    FocusScope.of(context).unfocus();
    final p = _problem();
    if (p != null) {
      _snack(p);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save deduction settings?'),
        content: const Text('These amounts are used the next time payroll is processed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    await _post('payroll/deductions', {
      for (final k in _type.keys) k: {'type': _type[k], 'fee': double.parse(_fee[k]!.text.trim())},
    });
  }

  Future<void> _levelForm([Map<String, dynamic>? l]) async {
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _LevelForm(level: l),
    );
    if (r == null) return;
    await _post('payroll/level', {if (l != null) 'id': l['id'], ...r});
  }

  Future<void> _deleteLevel(Map<String, dynamic> l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete salary level?'),
        content: Text('${l['name']} will be deleted. This works only when no staff member is on it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await _post('payroll/level/delete', {'id': l['id']});
  }

  Future<bool> _confirmDiscard() async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('You have changes that are not saved.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
        ],
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) {
    final dirty = _dirty;
    final onDeductions = widget.mode == PayrollRulesMode.deductions;
    final content = _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  ErrorBox(_error!),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: _load, child: const Text('Try again')),
                ]),
              )
            : Column(children: [
                if (_busy) const LinearProgressIndicator(minHeight: 3),
                Expanded(child: onDeductions ? _deductionsTab() : _levelsTab()),
              ]);
    final addLevel = (_loading || _error != null || onDeductions)
        ? null
        : FloatingActionButton.extended(
            onPressed: _busy ? null : _levelForm,
            icon: const Icon(Icons.add),
            label: const Text('Add level'),
          );
    if (widget.embedded) {
      return Stack(children: [
        content,
        if (addLevel != null) Positioned(right: 16, bottom: 16, child: addLevel),
      ]);
    }
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(onDeductions ? 'Deduction rules' : 'Salary levels')),
        floatingActionButton: addLevel,
        body: content,
        bottomNavigationBar: (_loading || _error != null || !onDeductions)
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    onPressed: (dirty && !_busy) ? _saveDeductions : null,
                    child: Text(dirty ? 'Save deductions' : 'No changes'),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _deductionsTab() {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        for (final k in _kinds)
          SettingsGroup(
            title: k[1],
            hint: k[0] == 'late' ? 'Staff who sign in after $_cutoff are late. Change the cutoff in General settings.' : null,
            children: [
              PickField<String>(
                value: _type[k[0]],
                decoration: const InputDecoration(labelText: 'Deduction type'),
                items: const [
                  DropdownMenuItem(value: 'amount', child: Text('Fixed amount')),
                  DropdownMenuItem(value: 'percentage', child: Text('Percentage of base salary')),
                ],
                onChanged: (v) => setState(() => _type[k[0]] = v ?? 'amount'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _fee[k[0]],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: InputDecoration(
                  labelText: 'Value (${k[2]})',
                  prefixText: _type[k[0]] == 'amount' ? '₦ ' : null,
                  suffixText: _type[k[0]] == 'percentage' ? '%' : null,
                ),
              ),
            ],
          ),
        Text('Payroll processing multiplies each value by the number of times it happened in the month.',
            style: t.bodySmall),
      ],
    );
  }

  Widget _levelsTab() {
    final cs = Theme.of(context).colorScheme;
    const green = Color(0xFF1E9E5A);
    if (_levels.isEmpty) {
      return ListView(children: const [
        Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: Text('No salary levels yet. Tap Add level.', textAlign: TextAlign.center)))
      ]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          for (var i = 0; i < _levels.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: Row(children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: green.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.payments_outlined, color: green),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_levels[i]['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(
                      '${naira((_levels[i]['base_amount'] as num))} · ${_levels[i]['staff_count']} staff',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                    ),
                  ]),
                ),
                PopupMenuButton<String>(
                  enabled: !_busy,
                  onSelected: (v) => v == 'edit' ? _levelForm(_levels[i]) : _deleteLevel(_levels[i]),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ]),
            ),
        ],
      ),
    );
  }
}

class _LevelForm extends StatefulWidget {
  final Map<String, dynamic>? level;
  const _LevelForm({this.level});

  @override
  State<_LevelForm> createState() => _LevelFormState();
}

class _LevelFormState extends State<_LevelForm> {
  late final TextEditingController _name = TextEditingController(text: widget.level?['name']?.toString() ?? '');
  late final TextEditingController _amount = TextEditingController(
      text: widget.level == null
          ? ''
          : (() {
              final n = widget.level!['base_amount'] as num;
              return n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);
            })());
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final a = double.tryParse(_amount.text.trim());
    if (_name.text.trim().isEmpty) return setState(() => _problem = 'Enter the level name.');
    if (a == null || a <= 0) return setState(() => _problem = 'Enter a base amount greater than zero.');
    Navigator.pop(context, {'name': _name.text.trim(), 'base_amount': a});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final edit = widget.level != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: const Color(0xFF1E9E5A).withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.payments_outlined, color: Color(0xFF1E9E5A)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(edit ? 'Edit salary level' : 'Add salary level', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Level name', hintText: 'Grade 1'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            decoration: const InputDecoration(labelText: 'Base amount (₦)', prefixText: '₦ '),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  edit
                      ? 'Changing the base amount affects staff on this level the next time salaries are synced.'
                      : 'The base amount is the monthly salary for staff on this level.',
                  style: TextStyle(fontSize: 12.5, color: cs.onSurface),
                ),
              ),
            ]),
          ),
          if (_problem != null) ...[const SizedBox(height: 10), ErrorBox(_problem!)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(edit ? 'Save changes' : 'Create level')),
        ]),
      ),
    );
  }
}
