import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'parent_sms_screens.dart' show BuySmsScreen;
import 'rk_kit.dart' show RkHeader;
import 'settings_widgets.dart';
import 'widgets.dart';

/// SMS sender name, delivery option, unit balance and a test message. Admin only.
class SettingsSmsScreen extends ConsumerStatefulWidget {
  const SettingsSmsScreen({super.key});

  @override
  ConsumerState<SettingsSmsScreen> createState() => _SettingsSmsScreenState();
}

class _SettingsSmsScreenState extends ConsumerState<SettingsSmsScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _testing = false;
  String? _error;

  final _sender = TextEditingController();
  final _phone = TextEditingController();
  bool _dnd = true;
  int _balance = 0;
  String _buyPath = '/admin/buy_sms_units.php';
  String _savedSender = '';
  bool _savedDnd = true;

  @override
  void initState() {
    super.initState();
    _sender.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _sender.dispose();
    _phone.dispose();
    super.dispose();
  }

  Map<String, dynamic> _asMap(dynamic v) => Map<String, dynamic>.from(v as Map);

  void _apply(dynamic d) {
    final m = _asMap(d);
    _savedSender = (m['sender_name'] ?? '').toString();
    _savedDnd = m['force_dnd'] == true;
    _sender.text = _savedSender;
    _dnd = _savedDnd;
    _balance = (m['balance_units'] as num?)?.toInt() ?? 0;
    _buyPath = (m['buy_path'] ?? _buyPath).toString();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await ref.read(appProvider.notifier).authed('GET', 'sms/settings');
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

  String get _cleanSender => _sender.text.replaceAll(' ', '');

  bool get _dirty => !_loading && (_cleanSender != _savedSender || _dnd != _savedDnd);

  String? get _senderProblem {
    final s = _cleanSender;
    if (s.isEmpty) return null;
    if (s.length > 11) return 'At most 11 characters.';
    if (!RegExp(r'^[A-Za-z0-9]+$').hasMatch(s)) return 'Letters and numbers only.';
    return null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_senderProblem != null) return;
    setState(() => _saving = true);
    try {
      final d = await ref
          .read(appProvider.notifier)
          .authed('POST', 'sms/settings', body: {'sender_name': _cleanSender, 'force_dnd': _dnd});
      if (!mounted) return;
      setState(() {
        _apply(d);
        _saving = false;
      });
      _snack('Sender preferences updated.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(e.message);
    }
  }

  Future<void> _test() async {
    FocusScope.of(context).unfocus();
    final p = _phone.text.trim();
    if (p.isEmpty) {
      _snack('Enter the phone number to test.');
      return;
    }
    final units = _dnd ? 2 : 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send test message?'),
        content: Text('One message to $p will use about $units unit(s) from your balance of $_balance.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _testing = true);
    try {
      final d = await ref.read(appProvider.notifier).authed('POST', 'sms/test', body: {'phone': p});
      if (!mounted) return;
      final m = _asMap(d);
      setState(() {
        _balance = (m['balance_units'] as num?)?.toInt() ?? _balance;
        _testing = false;
      });
      _snack((m['message'] ?? 'Test SMS sent.').toString());
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _testing = false);
      _snack(e.message);
    }
  }

  String get _buyUrl {
    final base = ref.read(appProvider).school?.apiBase ?? '';
    final i = base.indexOf('/api/');
    final host = i > 0 ? base.substring(0, i) : base;
    return '$host$_buyPath';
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
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final dirty = _dirty;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        body: Column(children: [
          RkHeader('SMS settings',
              subtitle: 'Sender name, delivery and balance',
              trailing: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(Icons.sms_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
              )),
          Expanded(
            child: _loading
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
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          gradient: brandGradient(cs),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('Available SMS balance',
                                  style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text('$_balance units',
                                  style: t.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                            ]),
                          ),
                          const Icon(Icons.sms, color: Colors.white38, size: 48),
                        ]),
                      ),
                      SettingsGroup(
                          title: 'Buy units',
                          hint: 'Pay online with Paystack inside the app. Your balance updates when the payment is confirmed.',
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(minimumSize: const Size(160, 44)),
                                onPressed: () async {
                                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuySmsScreen()));
                                  if (mounted) _load();
                                },
                                icon: const Icon(Icons.shopping_cart_outlined),
                                label: const Text('Buy SMS units'),
                              ),
                            ),
                          ]),
                      SettingsGroup(title: 'Sender preferences', children: [
                        TextField(
                          controller: _sender,
                          maxLength: 13,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            labelText: 'Sender name',
                            hintText: 'YOURSCHOOL',
                            helperText: 'Up to 11 letters or numbers. This is the name parents see.',
                            helperMaxLines: 2,
                            errorText: _senderProblem,
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 8),
                        SwitchRow(
                          title: 'Force DND delivery',
                          subtitle: 'Reaches parents who block promotional messages.',
                          value: _dnd,
                          onChanged: (v) => setState(() => _dnd = v),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            'Off: 1 unit per message page.\nOn: 2 units per message page.',
                            style: t.bodySmall,
                          ),
                        ),
                      ]),
                      SettingsGroup(
                          title: 'Test delivery',
                          hint: 'Send one message to your own phone to check the sender name. It uses units.',
                          children: [
                            TextField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                  labelText: 'Test phone number', hintText: '08012345678'),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _testing ? null : _test,
                              icon: _testing
                                  ? const SizedBox(
                                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.bolt),
                              label: Text(_testing ? 'Sending...' : 'Send test message'),
                            ),
                            if (dirty)
                              const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Text('Save your changes first so the test uses them.'),
                              ),
                          ]),
                    ],
                  )
          ),
        ]),
        bottomNavigationBar: _loading || _error != null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    onPressed: (dirty && !_saving && _senderProblem == null) ? _save : null,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : Text(dirty ? 'Save preferences' : 'No changes'),
                  ),
                ),
              ),
      ),
    );
  }
}
