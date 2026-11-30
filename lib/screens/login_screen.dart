import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_id.text.trim().isEmpty || _pw.text.isEmpty) {
      setState(() => _error = 'Enter your login ID and password.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).login(_id.text, _pw.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                  Text(school?.name ?? 'Recordly',
                      textAlign: TextAlign.center,
                      style: t.headlineSmall
                          ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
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
                    Text('Login to your account',
                        textAlign: TextAlign.center,
                        style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _id,
                      enabled: !_busy,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Login ID',
                        helperText:
                            'Staff: username, email or phone. Parents: email or phone. Students: registration number.',
                        helperMaxLines: 3,
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _pw,
                      enabled: !_busy,
                      obscureText: _hide,
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => _login(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => _hide = !_hide),
                        ),
                      ),
                    ),
                    if (message != null) ...[
                      const SizedBox(height: 12),
                      ErrorBox(message),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _login,
                      child: const Text('Sign in'),
                    ),
                    const SizedBox(height: 4),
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
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => ref.read(appProvider.notifier).changeSchool(),
                      child: const Text('Not your school? Change school'),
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
