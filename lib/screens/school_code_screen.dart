import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/models.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Step 1: type the school code. Step 2: confirm the school that was found.
class SchoolCodeScreen extends ConsumerStatefulWidget {
  const SchoolCodeScreen({super.key});

  @override
  ConsumerState<SchoolCodeScreen> createState() => _SchoolCodeScreenState();
}

class _SchoolCodeScreenState extends ConsumerState<SchoolCodeScreen> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;
  School? _found;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final code = _ctrl.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter your school code.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final school = await ref.read(appProvider.notifier).lookupSchool(code);
      if (school.expired) {
        setState(() => _error =
            'This school subscription has expired. Please contact the school.');
        return;
      }
      if (mounted) setState(() => _found = school);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final school = _found;
    if (school == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).selectSchool(school);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SingleChildScrollView(
        child: Column(children: [
          CurvedHeader(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 56),
            child: SafeArea(
              bottom: false,
              child: Column(children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: found == null
                      ? const SizedBox(height: 48)
                      : IconButton(
                          tooltip: 'Back',
                          color: Colors.white,
                          icon: const Icon(Icons.arrow_back),
                          onPressed: _busy ? null : () => setState(() => _found = null),
                        ),
                ),
                const BrandMark(size: 72),
                const SizedBox(height: 14),
                Text(found == null ? 'Find your school' : 'School found',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                  found == null
                      ? 'Enter the code your school gave you'
                      : 'Is this your school?',
                  style: const TextStyle(color: Colors.white70),
                ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: found == null
                    ? _entry(context)
                    : _confirmCard(context, found),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _entry(BuildContext context) {
    return Column(
      key: const ValueKey('entry'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'The school code is the first part of the school web address.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _ctrl,
          enabled: !_busy,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.go,
          keyboardType: TextInputType.url,
          onSubmitted: (_) => _find(),
          decoration: const InputDecoration(
            labelText: 'School code',
            hintText: 'for example: ahs',
            prefixIcon: Icon(Icons.apartment),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          ErrorBox(_error!),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _find,
          child: _busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5))
              : const Text('Find school'),
        ),
      ],
    );
  }

  Widget _confirmCard(BuildContext context, School s) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('found'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              SchoolLogo(url: s.logoUrl, size: 96),
              const SizedBox(height: 16),
              Text(s.name,
                  textAlign: TextAlign.center,
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              if ((s.motto ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(s.motto!, textAlign: TextAlign.center, style: t.bodyMedium),
              ],
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('${s.code}.recordly.ng',
                    style: TextStyle(
                        color: cs.onPrimaryContainer, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          ErrorBox(_error!),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _confirm,
          child: _busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5))
              : const Text('Continue'),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: _busy ? null : () => setState(() => _found = null),
          child: const Text('Not your school? Search again'),
        ),
      ],
    );
  }
}
