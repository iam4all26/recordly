import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'settings_widgets.dart';
import 'widgets.dart';

const _titles = {'paystack': 'Paystack', 'flutterwave': 'Flutterwave', 'bank': 'Bank transfer'};

/// Online payment gateways and bank details. Secret keys never come to the phone: only the last 4 characters. Admin only.
class SettingsPaymentsScreen extends ConsumerStatefulWidget {
  const SettingsPaymentsScreen({super.key});

  @override
  ConsumerState<SettingsPaymentsScreen> createState() => _SettingsPaymentsScreenState();
}

class _SettingsPaymentsScreenState extends ConsumerState<SettingsPaymentsScreen> {
  bool _loading = true;
  String? _error;
  int? _busyId;
  List<Map<String, dynamic>> _methods = [];
  List<String> _missing = [];
  String _bulk = 'flutterwave';

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _apply(dynamic d) {
    final m = Map<String, dynamic>.from(d as Map);
    _methods = ((m['methods'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _missing = ((m['missing_types'] as List?) ?? const []).map((e) => e.toString()).toList();
    _bulk = (m['bulk_provider'] ?? 'flutterwave').toString();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = await _ctrl.authed('GET', 'payments/settings');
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

  Future<void> _call(String path, Map<String, dynamic> body, {int? id}) async {
    setState(() => _busyId = id ?? -1);
    try {
      final d = await _ctrl.authed('POST', path, body: body);
      if (!mounted) return;
      setState(() => _apply(d));
      final msg = (d is Map ? d['message'] : null)?.toString();
      if (msg != null) _snack(msg);
    } on ApiException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _busyId = null);
  }

  Future<void> _delete(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete ${_titles[m['type']]}?'),
        content: const Text('Online payments through it will stop working until you add it again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await _call('payments/delete', {'id': m['id']}, id: (m['id'] as num).toInt());
  }

  Future<void> _openForm({Map<String, dynamic>? method, String? type}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _GatewayForm(method: method, type: type ?? method!['type'].toString()),
    );
    if (saved == true) await _load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Payments')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
                    if (_methods.isEmpty)
                      const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: Text('No payment method yet. Add one below.'))),
                    for (final m in _methods)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(
                                  child: Text(_titles[m['type']] ?? '${m['type']}',
                                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                              Switch(
                                value: m['active'] == true,
                                onChanged: _busyId != null
                                    ? null
                                    : (_) => _call('payments/toggle', {'id': m['id']}, id: (m['id'] as num).toInt()),
                              ),
                            ]),
                            if (m['type'] == 'bank') ...[
                              Text('${m['bank_name']}'),
                              Text('${m['account_number']}  -  ${m['account_name']}'),
                            ] else ...[
                              Text('Public key: ${m['public_key']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text('Secret key: ${m['secret_hint']}',
                                  style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                              if (m['type'] == 'paystack') Text('${m['email']}'),
                            ],
                            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                              TextButton.icon(
                                  onPressed: _busyId != null ? null : () => _openForm(method: m),
                                  icon: const Icon(Icons.edit, size: 18),
                                  label: const Text('Edit')),
                              TextButton.icon(
                                  onPressed: _busyId != null ? null : () => _delete(m),
                                  icon: const Icon(Icons.delete_outline, size: 18),
                                  label: const Text('Delete')),
                            ]),
                          ]),
                        ),
                      ),
                    if (_missing.isNotEmpty)
                      SettingsGroup(title: 'Add a payment method', children: [
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final m in _missing)
                            OutlinedButton.icon(
                                onPressed: () => _openForm(type: m),
                                icon: const Icon(Icons.add),
                                label: Text(_titles[m] ?? m)),
                        ]),
                      ]),
                    SettingsGroup(
                      title: 'Bulk transfers',
                      hint: 'Which provider sends salary and other bulk payouts.',
                      children: [
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'paystack', label: Text('Paystack')),
                            ButtonSegment(value: 'flutterwave', label: Text('Flutterwave')),
                          ],
                          selected: {_bulk},
                          onSelectionChanged: _busyId != null
                              ? null
                              : (s) => _call('payments/bulk', {'provider': s.first}),
                        ),
                      ],
                    ),
                  ]),
                ),
    );
  }
}

class _GatewayForm extends ConsumerStatefulWidget {
  final Map<String, dynamic>? method;
  final String type;
  const _GatewayForm({required this.method, required this.type});

  @override
  ConsumerState<_GatewayForm> createState() => _GatewayFormState();
}

class _GatewayFormState extends ConsumerState<_GatewayForm> {
  final Map<String, TextEditingController> _c = {};
  bool _active = true;
  bool _saving = false;
  String? _error;

  bool get _edit => widget.method != null;

  TextEditingController _ctl(String k, [String? init]) =>
      _c.putIfAbsent(k, () => TextEditingController(text: init ?? ''));

  @override
  void initState() {
    super.initState();
    final m = widget.method;
    _active = m == null ? true : m['active'] == true;
    for (final k in ['public_key', 'email', 'bank_name', 'account_number', 'account_name', 'iban', 'swift_code']) {
      _ctl(k, m?[k]?.toString());
    }
    _ctl('secret_key');
    _ctl('encryption_key');
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(String k, String label, {String? hint, bool secret = false, TextInputType? type}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: _ctl(k),
          autocorrect: false,
          keyboardType: type,
          obscureText: secret,
          enableSuggestions: !secret,
          decoration: InputDecoration(labelText: label, helperText: hint),
        ),
      );

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = <String, dynamic>{
      if (_edit) 'id': widget.method!['id'] else 'type': widget.type,
      'active': _active,
      for (final e in _c.entries) e.key: e.value.text.trim(),
    };
    try {
      await ref.read(appProvider.notifier).authed('POST', 'payments/save', body: body);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final keep = _edit ? 'Leave empty to keep the saved key' : null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${_edit ? 'Edit' : 'Add'} ${_titles[widget.type]}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          if (_error != null) ErrorBox(_error!),
          if (widget.type == 'paystack') ...[
            _field('public_key', 'Public key', hint: 'Starts with pk_'),
            _field('secret_key', 'Secret key', hint: keep ?? 'Starts with sk_', secret: true),
            _field('email', 'Paystack account email', type: TextInputType.emailAddress),
          ] else if (widget.type == 'flutterwave') ...[
            _field('public_key', 'Public key'),
            _field('secret_key', 'Secret key', hint: keep, secret: true),
            _field('encryption_key', 'Encryption key', hint: keep, secret: true),
          ] else ...[
            _field('bank_name', 'Bank name'),
            _field('account_number', 'Account number', type: TextInputType.number),
            _field('account_name', 'Account name'),
            _field('iban', 'IBAN (optional)'),
            _field('swift_code', 'SWIFT code (optional)'),
          ],
          SwitchRow(
              title: 'Active',
              subtitle: 'Show this option to parents when paying',
              value: _active,
              onChanged: (v) => setState(() => _active = v)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save'),
            ),
          ),
        ]),
      ),
    );
  }
}
