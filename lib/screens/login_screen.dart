import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../cbt_exam/cbt_entry_screen.dart';
import 'widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _id = TextEditingController();
  String _pin = '';
  bool _step2 = false;
  bool _busy = false;
  List<String> _keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_id.text.trim().isEmpty || _pin.length != 6) {
      setState(() => _error = 'Enter your 6-digit password.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).login(_id.text, _pin);
    } on ApiException catch (e) {
      if (mounted) setState(() {
        _error = e.message;
        _pin = '';
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _supportLogin() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).supportLogin(_id.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _next() {
    if (_id.text.trim().isEmpty) {
      setState(() => _error = 'Enter your username, email or phone.');
      return;
    }
    if (_id.text.contains('autologin=')) {
      _supportLogin();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _pin = '';
      _step2 = true;
    });
  }

  void _digit(String d) {
    if (_busy || _pin.length >= 6) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin += d;
      _error = null;
    });
    // The sixth digit signs the user in automatically (a short pause lets the last dot show first).
    if (_pin.length == 6) {
      Future.delayed(const Duration(milliseconds: 180), () {
        if (mounted && !_busy && _pin.length == 6) _login();
      });
    }
  }

  void _back() {
    if (_busy || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _shuffle() {
    setState(() => _keys = [..._keys]..shuffle(Random()));
  }

  /// White in light mode (unchanged); a dark surface in night mode so the dots and digits stay readable.
  Color _fieldFill(BuildContext context) {
    final t = Theme.of(context);
    return t.brightness == Brightness.dark ? t.colorScheme.surfaceContainerHigh : Colors.white;
  }

  Widget _pinBoxes(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var i = 0; i < 6; i++)
        Container(
          width: 42,
          height: 52,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: _fieldFill(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: i == _pin.length ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6),
                width: i == _pin.length ? 2 : 1),
            boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: 0.10), blurRadius: 8, offset: const Offset(0, 3))],
          ),
          alignment: Alignment.center,
          child: i < _pin.length
              ? Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: cs.onSurface, shape: BoxShape.circle))
              : null,
        ),
    ]);
  }

  Widget _keypad(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget key(Widget child, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.all(5),
          child: Material(
            color: _fieldFill(context),
            elevation: 3,
            shadowColor: cs.primary.withValues(alpha: 0.22),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4))),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _busy ? null : onTap,
              child: SizedBox(height: 54, child: Center(child: child)),
            ),
          ),
        );
    Widget digit(String d) => key(
        Text(d, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        () => _digit(d));
    final rows = <Widget>[
      for (var r = 0; r < 3; r++)
        Row(children: [
          for (var c = 0; c < 3; c++) Expanded(child: digit(_keys[r * 3 + c])),
        ]),
      Row(children: [
        Expanded(child: key(const Icon(Icons.shuffle), _shuffle)),
        Expanded(child: digit(_keys[9])),
        Expanded(child: key(Icon(Icons.backspace_outlined, color: cs.error), _back)),
      ]),
    ];
    return Column(children: rows);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final school = app.school;
    final t = Theme.of(context).textTheme;
    final message = _error ?? app.notice;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(children: [
        SingleChildScrollView(
          child: Column(children: [
            CurvedHeader(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 56),
              child: SafeArea(
                bottom: false,
                child: Column(children: [
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: const [
                        BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6)),
                      ],
                    ),
                    child: SchoolLogo(url: school?.logoUrl, size: 84),
                  ),
                  const SizedBox(height: 14),
                  Text((school?.name ?? 'Recordly').toUpperCase(),
                      textAlign: TextAlign.center,
                      style: t.headlineSmall
                          ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800, height: 1.15)),
                  if ((school?.motto ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(school!.motto!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_step2) ...[
                      Text('Login to your account',
                          textAlign: TextAlign.center,
                          style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 20),
                      FormPanel(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          TextField(
                            controller: _id,
                            enabled: !_busy,
                            autocorrect: false,
                            enableSuggestions: false,
                            textInputAction: TextInputAction.go,
                            onSubmitted: (_) => _next(),
                            keyboardType: TextInputType.emailAddress,
                            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                            decoration: const InputDecoration(
                              labelText: 'Username, email or phone',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                          ),
                          const SizedBox(height: 10),
                          const InfoChip('Students: use your registration number.'),
                          if (message != null) ...[
                            const SizedBox(height: 12),
                            ErrorBox(message),
                          ],
                          const SizedBox(height: 16),
                          FilledButton(onPressed: _busy ? null : _next, child: const ArrowLabel('Continue')),
                        ]),
                      ),
                    ] else ...[
                      FormPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Expanded(
                          child: Text('Welcome ${_id.text.trim()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                    _step2 = false;
                                    _pin = '';
                                    _error = null;
                                  }),
                          child: const Text('Not you?'),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      Text('Enter your 6-digit password',
                          style: t.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 14),
                      _pinBoxes(context),
                      if (message != null) ...[
                        const SizedBox(height: 12),
                        ErrorBox(message),
                      ],
                      const SizedBox(height: 14),
                      _keypad(context),
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: (_busy || _pin.length != 6) ? null : _login,
                        child: const ArrowLabel('Sign in'),
                      ),
                      ])),
                    ],
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CbtEntryScreen())),
                      icon: const Icon(Icons.quiz_outlined),
                      label: const Text('CBT exam'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(const SnackBar(
                                content: Text(
                                    'To reset your password, please contact your school administrator.'))),
                      child: const Text('Forgot password?'),
                    ),
                    const SizedBox(height: 6),
                    const LabelDivider('Not your school?'),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => ref.read(appProvider.notifier).changeSchool(),
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('Change school'),
                    ),
                  ],
                ),
              ),
            ),
          ]),
        ),
        if (_busy) const Positioned.fill(child: _SigningIn()),
      ]),
    );
  }
}

/// Full-screen "Signing in" state shown while the server checks the account.
class _SigningIn extends StatelessWidget {
  const _SigningIn();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(
              width: 72,
              height: 72,
              child: CircularProgressIndicator(strokeWidth: 6),
            ),
            const SizedBox(height: 28),
            Text('Signing in...',
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('Verifying your account and preparing your dashboard.',
                textAlign: TextAlign.center, style: t.bodyMedium),
          ]),
        ),
      ),
    );
  }
}
