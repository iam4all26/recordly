import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'settings_widgets.dart';
import 'widgets.dart';

const _titles = {'paystack': 'Paystack', 'flutterwave': 'Flutterwave', 'bank': 'Bank transfer'};
const _icons = {'paystack': Icons.credit_card, 'flutterwave': Icons.swap_horiz, 'bank': Icons.account_balance};
const _colors = {'paystack': Color(0xFF0BA4DB), 'flutterwave': Color(0xFFF08A1C), 'bank': Color(0xFF16A34A)};
const _blurbs = {
  'paystack': 'Cards, bank and USSD payments by parents',
  'flutterwave': 'Cards, bank and mobile money payments',
  'bank': 'Parents pay into your bank account directly',
};

Color _pyColor(Object? type) => _colors['$type'] ?? const Color(0xFF4A6BFF);
IconData _pyIcon(Object? type) => _icons['$type'] ?? Icons.payments_outlined;

/// Standard header: back tile, title, subtitle and a large faint icon.
Widget _pyHeader(BuildContext context, String title, String subtitle, IconData icon) {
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
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

/// A label and its value inside the grey inset box of a payment card.
class _PyLine extends StatelessWidget {
  final String label;
  final String value;
  const _PyLine(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 92, child: Text(label, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))),
        Expanded(child: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}

class _PyAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  const _PyAction(this.icon, this.label, this.color, this.onTap);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
          ]),
        ),
      ),
    );
  }
}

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
    final saved = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _GatewayForm(method: method, type: type ?? method!['type'].toString()),
    );
    if (saved == true) await _load(quiet: true);
  }

  Widget _methodCard(Map<String, dynamic> m) {
    final cs = Theme.of(context).colorScheme;
    final on = m['active'] == true;
    final good = Colors.green.shade600;
    final type = '${m['type']}';
    final busy = _busyId != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 6),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ColorTile(_pyIcon(type), color: _pyColor(type), size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_titles[type] ?? type, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(on ? 'Shown to parents' : 'Hidden from parents',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? good : cs.onSurfaceVariant)),
            ]),
          ),
          Switch(
            value: on,
            onChanged: busy ? null : (_) => _call('payments/toggle', {'id': m['id']}, id: (m['id'] as num).toInt()),
          ),
        ]),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(right: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(children: [
            if (type == 'bank') ...[
              _PyLine('Bank', '${m['bank_name']}'),
              _PyLine('Account no.', '${m['account_number']}'),
              _PyLine('Account name', '${m['account_name']}'),
            ] else ...[
              _PyLine('Public key', '${m['public_key']}'),
              _PyLine('Secret key', '${m['secret_hint']}'),
              if (type == 'paystack') _PyLine('Email', '${m['email']}'),
            ],
          ]),
        ),
        const SizedBox(height: 6),
        Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          _PyAction(Icons.edit_outlined, 'Edit', cs.primary, busy ? null : () => _openForm(method: m)),
          _PyAction(Icons.delete_outline, 'Delete', cs.error, busy ? null : () => _delete(m)),
        ]),
      ]),
    );
  }

  Widget _addRow(String type) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _openForm(type: type),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              ColorTile(_pyIcon(type), color: _pyColor(type), size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_titles[type] ?? type, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                  Text(_blurbs[type] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ]),
              ),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.add, size: 20, color: cs.primary),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _bulkChoice(String value, String label) {
    final cs = Theme.of(context).colorScheme;
    final on = _bulk == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _busyId != null || on ? null : () => _call('payments/bulk', {'provider': value}),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: on ? cs.primary.withValues(alpha: 0.14) : cs.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? cs.primary : Colors.transparent, width: 1.6),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(on ? Icons.radio_button_checked : Icons.radio_button_off, size: 20, color: on ? cs.primary : cs.onSurfaceVariant),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? cs.primary : cs.onSurface)),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _pyHeader(context, 'Payments', 'Online payments and bank details', Icons.payments_outlined),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                        if (_methods.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                            child: Column(children: [
                              ColorTile(Icons.account_balance_wallet_outlined, color: cs.primary, size: 64),
                              const SizedBox(height: 16),
                              const Text('No payment method yet', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text('Add one below so parents can pay fees online.',
                                  textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
                            ]),
                          ),
                        for (final m in _methods) _methodCard(m),
                        if (_missing.isNotEmpty)
                          SettingsGroup(
                            title: 'Add a payment method',
                            hint: 'Choose how parents can pay.',
                            icon: Icons.add_card,
                            children: [for (final m in _missing) _addRow(m)],
                          ),
                        SettingsGroup(
                          title: 'Bulk transfers',
                          hint: 'Which provider sends salary and other bulk payouts.',
                          icon: Icons.send_to_mobile,
                          children: [
                            Row(children: [
                              _bulkChoice('paystack', 'Paystack'),
                              const SizedBox(width: 10),
                              _bulkChoice('flutterwave', 'Flutterwave'),
                            ]),
                          ],
                        ),
                      ]),
                    ),
        ),
      ]),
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

  Widget _field(String k, String label, {String? hint, bool secret = false, TextInputType? type, IconData? icon}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: _ctl(k),
          autocorrect: false,
          keyboardType: type,
          obscureText: secret,
          enableSuggestions: !secret,
          decoration: InputDecoration(labelText: label, helperText: hint, prefixIcon: icon == null ? null : Icon(icon)),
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
          Row(children: [
            ColorTile(_pyIcon(widget.type), color: _pyColor(widget.type), size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_edit ? 'Edit' : 'Add'} ${_titles[widget.type]}',
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                Text(_blurbs[widget.type] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 12)],
          if (widget.type == 'paystack') ...[
            _field('public_key', 'Public key', hint: 'Starts with pk_', icon: Icons.key_outlined),
            _field('secret_key', 'Secret key', hint: keep ?? 'Starts with sk_', secret: true, icon: Icons.lock_outline),
            _field('email', 'Paystack account email', type: TextInputType.emailAddress, icon: Icons.mail_outline),
          ] else if (widget.type == 'flutterwave') ...[
            _field('public_key', 'Public key', icon: Icons.key_outlined),
            _field('secret_key', 'Secret key', hint: keep, secret: true, icon: Icons.lock_outline),
            _field('encryption_key', 'Encryption key', hint: keep, secret: true, icon: Icons.enhanced_encryption_outlined),
          ] else ...[
            _field('bank_name', 'Bank name', icon: Icons.account_balance_outlined),
            _field('account_number', 'Account number', type: TextInputType.number, icon: Icons.pin_outlined),
            _field('account_name', 'Account name', icon: Icons.person_outline),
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
