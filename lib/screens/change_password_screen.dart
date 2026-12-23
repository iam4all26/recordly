import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;

/// Warns a staff member who still uses the factory password 123456 and offers to change it.
Future<void> showDefaultPasswordPrompt(BuildContext context) async {
  final change = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      icon: Icon(Icons.warning_amber_rounded, color: Colors.red.shade600, size: 36),
      title: const Text('Change your password now'),
      content: const Text(
        'Your password is still 123456. It is the first thing anyone will try. '
        'Someone could sign in as you, change attendance, scores or payroll in your name, and see private school and student information.\n\n'
        'Choose a new 6-digit password that only you know.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Later')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Change password')),
      ],
    ),
  );
  if (change == true && context.mounted) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen()));
  }
}

/// Current password, then a new 6-digit password and its confirmation. Digits only: no letters, no spaces.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _hide = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cur = _current.text, nw = _new.text, cf = _confirm.text;
    String? err;
    if (cur.isEmpty) {
      err = 'Enter your current password.';
    } else if (!RegExp(r'^\d{6}$').hasMatch(nw)) {
      err = 'The new password must be exactly 6 digits.';
    } else if (nw != cf) {
      err = 'The new password and the confirmation do not match.';
    } else if (nw == '123456') {
      err = 'Choose a password other than 123456. It is too easy to guess.';
    } else if (nw == cur) {
      err = 'The new password must be different from the current one.';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'account/password', body: {'current': cur, 'new_password': nw, 'confirm_password': cf});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed.')));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not change the password. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, {bool digits = true, TextInputAction action = TextInputAction.next, VoidCallback? onDone}) {
    return TextField(
      controller: c,
      obscureText: _hide,
      keyboardType: TextInputType.number,
      textInputAction: action,
      enableSuggestions: false,
      autocorrect: false,
      maxLength: digits ? 6 : 12,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(digits ? 6 : 12)],
      onSubmitted: onDone == null ? null : (_) => onDone(),
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _hide = !_hide)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
      RkHeader('Change password', subtitle: 'Use 6 digits', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.lock_outline, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        Text('Use exactly 6 digits. Numbers only: no letters, no spaces.', style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 16),
        _field(_current, 'Current password', digits: false),
        const SizedBox(height: 12),
        _field(_new, 'New password (6 digits)'),
        const SizedBox(height: 12),
        _field(_confirm, 'Confirm new password', action: TextInputAction.done, onDone: _busy ? null : _save),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Change password'),
        ),
      ])),
      ]),
    );
  }
}
