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
  final Map<String, bool> _on = {'late': true, 'absent': true, 'misconduct': true};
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
        for (final k in _type.keys) k: [_type[k], double.tryParse(_fee[k]!.text.trim()) ?? -1, _on[k]],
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
      _on[k] = (((one['fee'] as num?) ?? 0) > 0);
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
      if (_on[k[0]] != true) continue;
      final v = double.tryParse(_fee[k[0]]!.text.trim());
      if (v != null && v == 0) return 'Enter a value above zero for ${k[1].toLowerCase()}, or switch the rule off.';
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
      for (final k in _type.keys) k: {'type': _type[k], 'fee': _on[k] == true ? double.parse(_fee[k]!.text.trim()) : 0},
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
        body: Column(children: [
          _header(onDeductions ? 'Deduction rules' : 'Salary levels', onDeductions ? 'Automated payroll deductions' : 'Create and manage salary levels',
              onDeductions ? Icons.rule : Icons.layers_outlined),
          Expanded(child: content),
        ]),
        bottomNavigationBar: (_loading || _error != null)
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: onDeductions
                      ? FilledButton(
                          onPressed: (dirty && !_busy) ? _saveDeductions : null,
                          child: Text(dirty ? 'Save deductions' : 'No changes'),
                        )
                      : FilledButton.icon(
                          onPressed: _busy ? null : _levelForm,
                          icon: const Icon(Icons.add),
                          label: const Text('Add salary level'),
                        ),
                ),
              ),
      ),
    );
  }

  Widget _header(String title, String subtitle, IconData icon) => CurvedHeader(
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
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ]),
              ),
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: Colors.white),
              ),
            ]),
          ),
        ),
      );

  IconData _kindIcon(String k) => k == 'late' ? Icons.timer_outlined : (k == 'absent' ? Icons.event_busy_outlined : Icons.warning_amber_rounded);
  Color _kindColor(String k) => k == 'late' ? const Color(0xFF6C4DD8) : (k == 'absent' ? const Color(0xFFE5484D) : const Color(0xFFE5484D));

  String _kindSub(List<String> k) => k[0] == 'late'
      ? 'Staff who sign in after $_cutoff are late.'
      : (k[0] == 'absent' ? 'Deducted per absent day.' : 'Deducted per case.');

  Future<void> _editRule(List<String> k) async {
    final r = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
      builder: (_) => _RuleEditScreen(
        title: k[1],
        sub: _kindSub(k),
        per: k[2],
        icon: _kindIcon(k[0]),
        color: _kindColor(k[0]),
        type: _type[k[0]] ?? 'amount',
        value: _fee[k[0]]!.text,
        on: _on[k[0]] == true,
      ),
    ));
    if (r == null) return;
    setState(() {
      _type[k[0]] = r['type'] as String;
      _fee[k[0]]!.text = r['value'] as String;
      _on[k[0]] = r['on'] as bool;
    });
    await _saveDeductions();
  }

  Widget _deductionsTab() {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        for (final k in _kinds)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _busy ? null : () => _editRule(k),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: _kindColor(k[0]).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                    child: Icon(_kindIcon(k[0]), color: _kindColor(k[0])),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    onTap: _busy ? null : () => _editRule(k),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(k[1], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text(_kindSub(k), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                    ]),
                  ),
                ),
                Switch(value: _on[k[0]] == true, onChanged: (v) => setState(() => _on[k[0]] = v)),
              ]),
              if (_on[k[0]] == true) ...[
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    flex: 3,
                    child: PickCard<String>(
                      value: _type[k[0]],
                      label: 'Type',
                      icon: Icons.percent,
                      items: const [
                        DropdownMenuItem(value: 'amount', child: Text('Fixed amount')),
                        DropdownMenuItem(value: 'percentage', child: Text('Percentage of base salary')),
                      ],
                      onChanged: (v) => setState(() => _type[k[0]] = v ?? 'amount'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _fee[k[0]],
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                      decoration: InputDecoration(
                        labelText: 'Value',
                        prefixText: _type[k[0]] == 'amount' ? '₦ ' : null,
                        suffixText: _type[k[0]] == 'percentage' ? '%' : null,
                      ),
                    ),
                  ),
                ]),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 58),
                  child: Text('Off - no deduction is made.', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ),
            ]),
          ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.info_outline, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            const Expanded(child: Text('Payroll processing multiplies each value by the number of times it happened in the month. Tap a rule to edit it on its own page.', style: TextStyle(fontSize: 12.5))),
          ]),
        ),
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
        padding: EdgeInsets.fromLTRB(16, 12, 16, widget.embedded ? 96 : 24),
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

/// Edit one deduction rule on its own page. Returns {type, value, on} when saved.
class _RuleEditScreen extends StatefulWidget {
  final String title, sub, per, type, value;
  final IconData icon;
  final Color color;
  final bool on;
  const _RuleEditScreen({required this.title, required this.sub, required this.per, required this.icon, required this.color, required this.type, required this.value, required this.on});

  @override
  State<_RuleEditScreen> createState() => _RuleEditScreenState();
}

class _RuleEditScreenState extends State<_RuleEditScreen> {
  late String _type = widget.type;
  late bool _on = widget.on;
  late final TextEditingController _val = TextEditingController(text: widget.value);
  String? _problem;

  @override
  void dispose() {
    _val.dispose();
    super.dispose();
  }

  void _save() {
    final v = double.tryParse(_val.text.trim());
    if (_on) {
      if (v == null || v <= 0) return setState(() => _problem = 'Enter a value above zero, or switch the rule off.');
      if (_type == 'percentage' && v > 100) return setState(() => _problem = 'A percentage cannot be more than 100.');
    }
    Navigator.pop(context, {'type': _type, 'value': _val.text.trim().isEmpty ? '0' : _val.text.trim(), 'on': _on});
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
                const Expanded(child: Text('Edit deduction rule', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
              ]),
            ),
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
                  child: Icon(widget.icon, color: widget.color, size: 28),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(widget.sub, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            PickCard<String>(
              value: _type,
              label: 'Deduction type',
              icon: Icons.percent,
              items: const [
                DropdownMenuItem(value: 'amount', child: Text('Fixed amount')),
                DropdownMenuItem(value: 'percentage', child: Text('Percentage of base salary')),
              ],
              onChanged: (v) => setState(() => _type = v ?? 'amount'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _val,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              decoration: InputDecoration(
                labelText: 'Value (${widget.per})',
                prefixText: _type == 'amount' ? '₦ ' : null,
                suffixText: _type == 'percentage' ? '%' : null,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline, size: 18, color: cs.primary),
                const SizedBox(width: 8),
                const Expanded(child: Text('The payroll processing multiplies this value by the number of occurrences.', style: TextStyle(fontSize: 12.5))),
              ]),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
              ),
              child: Row(children: [
                const Expanded(child: Text('Enable this rule', style: TextStyle(fontWeight: FontWeight.w700))),
                Switch(value: _on, onChanged: (v) => setState(() => _on = v)),
              ]),
            ),
            if (_problem != null) ...[const SizedBox(height: 10), ErrorBox(_problem!)],
            const SizedBox(height: 18),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: const Text('Save changes')),
          ]),
        ),
      ]),
    );
  }
}
