import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'linked_schools.dart';
import 'school_switch_overlay.dart';

/// For owners who run more than one school: link the schools once, then open any of them as its admin. Admin only.
class SwitchSchoolScreen extends ConsumerStatefulWidget {
  const SwitchSchoolScreen({super.key});

  @override
  ConsumerState<SwitchSchoolScreen> createState() => _SwitchSchoolScreenState();
}

class _SwitchSchoolScreenState extends ConsumerState<SwitchSchoolScreen> {
  bool _loading = true;
  String? _error;
  String _currentName = '';
  String _currentCode = '';
  List<Map<String, dynamic>> _linked = [];
  String? _busy; // code of the school being opened

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', 'schools/linked') as Map);
      if (!mounted) return;
      ref.invalidate(linkedSchoolsProvider); // the home screen button follows this list
      final cur = Map<String, dynamic>.from((d['current'] ?? {}) as Map);
      setState(() {
        _currentName = '${cur['name'] ?? ''}';
        _currentCode = '${cur['code'] ?? ''}';
        _linked = ((d['linked'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your schools. Check your connection.';
        _loading = false;
      });
    }
  }

  Future<void> _open(Map<String, dynamic> s) async {
    setState(() => _busy = '${s['code']}');
    final err = await switchSchoolAnimated(context, ref, code: '${s['code']}', name: '${s['name']}');
    if (err != null) _say(err);
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _remove(Map<String, dynamic> s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this school?'),
        content: Text('${s['name']} will be taken off your list. Nothing inside the school is changed. You can link it again later.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final ctrl = ref.read(appProvider.notifier);
      await ctrl.authed('POST', 'schools/unlink', body: {'code': '${s['code']}'});
      await ctrl.forgetLinkedSession('${s['code']}');
      _say('Removed.');
      _load();
    } on ApiException catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Could not remove it. Try again.');
    }
  }

  Future<void> _add() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => const _AddSchoolSheet(),
    );
    if (done == true) {
      _say('School linked. You can open it from the list.');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Switch school')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: _load, child: const Text('Try again')),
                    ]),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Text('If you run more than one school, link them here once. Then you can open any of them as its admin without signing in again. The schools stay completely separate.',
                        style: TextStyle(color: cs.onSurfaceVariant, height: 1.35)),
                    const SizedBox(height: 14),
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(backgroundColor: cs.primaryContainer, child: Icon(Icons.check, color: cs.onPrimaryContainer)),
                        title: Text(_currentName.isEmpty ? _currentCode : _currentName, style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: const Text('You are in this school now'),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text('Your other schools', style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
                    const SizedBox(height: 8),
                    if (_linked.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text('No other school is linked yet. Tap "Add another school" below.', style: TextStyle(color: cs.onSurfaceVariant)),
                        ),
                      ),
                    for (final s in _linked)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: cs.secondaryContainer,
                            child: Text('${s['name']}'.isEmpty ? '?' : '${s['name']}'[0].toUpperCase(), style: TextStyle(color: cs.onSecondaryContainer, fontWeight: FontWeight.w800)),
                          ),
                          title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('${s['code']}.recordly.ng${s['status'] == 'suspended' ? '  -  suspended' : (s['status'] == 'expired' ? '  -  subscription expired' : '')}'),
                          trailing: _busy == '${s['code']}'
                              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                              : Row(mainAxisSize: MainAxisSize.min, children: [
                                  FilledButton.tonal(
                                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                                    onPressed: _busy != null ? null : () => _open(s),
                                    child: const Text('Open'),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove',
                                    onPressed: _busy != null ? null : () => _remove(s),
                                    icon: const Icon(Icons.close),
                                  ),
                                ]),
                        ),
                      ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                      onPressed: _add,
                      icon: const Icon(Icons.add_business_outlined),
                      label: const Text('Add another school'),
                    ),
                  ]),
                ),
    );
  }
}

class _AddSchoolSheet extends ConsumerStatefulWidget {
  const _AddSchoolSheet();

  @override
  ConsumerState<_AddSchoolSheet> createState() => _AddSchoolSheetState();
}

class _AddSchoolSheetState extends ConsumerState<_AddSchoolSheet> {
  final _code = TextEditingController();
  final _login = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _login.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.trim().isEmpty || _login.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'Fill in all three boxes.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'schools/link', body: {
        'code': _code.text.trim(),
        'login_id': _login.text.trim(),
        'password': _pass.text,
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not link the school. Check your connection.';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Add another school', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Enter the other school\'s code and your admin login there. It is checked once to prove you run that school. The password is not saved.',
              style: TextStyle(color: cs.onSurfaceVariant, height: 1.35)),
          const SizedBox(height: 14),
          TextField(
            controller: _code,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'School code', hintText: 'the part before .recordly.ng', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _login,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Your admin login ID in that school', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _pass,
            obscureText: _hide,
            decoration: InputDecoration(
              labelText: 'Your admin password in that school',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(onPressed: () => setState(() => _hide = !_hide), icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined)),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: cs.error)),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: _busy ? null : _submit,
              child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Text('Link school'),
            ),
          ),
        ]),
      ),
    );
  }
}
