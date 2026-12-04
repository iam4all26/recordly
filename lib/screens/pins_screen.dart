import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

List<Map<String, dynamic>> _maps(dynamic l) =>
    ((l as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

Color _pinColor(String s) {
  switch (s) {
    case 'used':
      return Colors.blueGrey.shade600;
    case 'taken':
      return Colors.purple.shade600;
    case 'exhausted':
      return Colors.red.shade600;
    default:
      return Colors.green.shade700;
  }
}

String _pinLabel(String s) {
  switch (s) {
    case 'used':
      return 'Used';
    case 'taken':
      return 'Taken';
    case 'exhausted':
      return 'Exhausted';
    default:
      return 'Available';
  }
}

/// Result PINs: see them, filter them, generate new ones for a term and delete unused ones.
class PinsScreen extends ConsumerStatefulWidget {
  const PinsScreen({super.key});

  @override
  ConsumerState<PinsScreen> createState() => _PinsScreenState();
}

class _PinsScreenState extends ConsumerState<PinsScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _pins = [];
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _terms = [];
  Map<String, dynamic> _counts = {};
  int _page = 1, _pages = 1, _total = 0;
  int? _currentSession, _currentTerm;
  String _status = 'all';
  int? _sessionFilter;
  bool _loading = true, _more = false;
  String? _error;
  final Set<String> _picked = {};

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Map<String, dynamic> _query(int page) => {
        'status': _status,
        if (_sessionFilter != null) 'session_id': _sessionFilter,
        if (_search.text.trim().isNotEmpty) 'search': _search.text.trim(),
        'page': page,
      };

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _picked.clear();
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'pins', query: _query(1)) as Map);
      _apply(d, reset: true);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _apply(Map<String, dynamic> d, {required bool reset}) {
    final list = _maps(d['pins']);
    if (reset) {
      _pins = list;
    } else {
      _pins = [..._pins, ...list];
    }
    _page = (d['page'] as num?)?.toInt() ?? 1;
    _pages = (d['pages'] as num?)?.toInt() ?? 1;
    _total = (d['total'] as num?)?.toInt() ?? 0;
    _counts = Map<String, dynamic>.from((d['counts'] as Map?) ?? const {});
    _sessions = _maps(d['sessions']);
    _terms = _maps(d['terms']);
    _currentSession = (d['current_session_id'] as num?)?.toInt();
    _currentTerm = (d['current_term_id'] as num?)?.toInt();
  }

  Future<void> _loadMore() async {
    if (_more || _page >= _pages) return;
    setState(() => _more = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'pins', query: _query(_page + 1)) as Map);
      _apply(d, reset: false);
    } catch (_) {}
    if (mounted) setState(() => _more = false);
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _generate() async {
    final made = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _GenerateForm(sessions: _sessions, terms: _terms, session: _currentSession, term: _currentTerm),
    );
    if (made == null || made.isEmpty || !mounted) return;
    await showDialog<void>(context: context, builder: (_) => _NewPinsDialog(made));
    if (mounted) _load();
  }

  Future<void> _deleteSelected() async {
    final n = _picked.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete PINs'),
        content: Text('Delete $n selected PIN${n == 1 ? '' : 's'}? Used, taken and exhausted PINs are kept automatically.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final d = await _ctrl.authed('POST', 'pins/delete', body: {'pins': _picked.toList()});
      if (mounted) _say((d is Map ? d['message'] : null)?.toString() ?? 'Done.');
    } on ApiException catch (e) {
      if (mounted) _say(e.message);
    }
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final selecting = _picked.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(selecting ? '${_picked.length} selected' : 'Result PINs'),
        leading: selecting ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_picked.clear)) : null,
        actions: [if (selecting) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _deleteSelected)],
      ),
      floatingActionButton: (_loading || _error != null || selecting)
          ? null
          : FloatingActionButton.extended(onPressed: _generate, icon: const Icon(Icons.add), label: const Text('Generate PINs')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              ErrorBox(_error!)
            else ...[
              Row(children: [
                for (final k in const ['available', 'used', 'taken', 'exhausted'])
                  Expanded(
                    child: Card(
                      margin: const EdgeInsets.only(right: 6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(children: [
                          Text('${_counts[k] ?? 0}', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: _pinColor(k))),
                          Text(_pinLabel(k), style: tt.labelSmall),
                        ]),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 8),
              TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  labelText: 'Search a PIN or student',
                  suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _load),
                ),
              ),
              const SizedBox(height: 4),
              PickField<String>(
                value: _status,
                decoration: const InputDecoration(labelText: 'Show'),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All PINs')),
                  DropdownMenuItem(value: 'available', child: Text('Available')),
                  DropdownMenuItem(value: 'used', child: Text('Used')),
                  DropdownMenuItem(value: 'taken', child: Text('Taken (bought, not used)')),
                  DropdownMenuItem(value: 'exhausted', child: Text('Exhausted')),
                ],
                onChanged: (v) {
                  _status = v ?? 'all';
                  _load();
                },
              ),
              PickField<int>(
                value: _sessionFilter ?? 0,
                decoration: const InputDecoration(labelText: 'Session'),
                items: [
                  const DropdownMenuItem(value: 0, child: Text('All sessions')),
                  for (final s in _sessions) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}')),
                ],
                onChanged: (v) {
                  _sessionFilter = (v == null || v == 0) ? null : v;
                  _load();
                },
              ),
              const SizedBox(height: 8),
              Text('$_total PIN${_total == 1 ? '' : 's'}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(height: 6),
              if (_pins.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: Text('No PINs match.')))
              else
                for (final p in _pins) _pinTile(p, cs, tt),
              if (_page < _pages)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton(
                    onPressed: _more ? null : _loadMore,
                    child: _more ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Load more'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pinTile(Map<String, dynamic> p, ColorScheme cs, TextTheme tt) {
    final pin = '${p['pin']}';
    final status = '${p['status']}';
    final removable = status == 'available';
    final sel = _picked.contains(pin);
    final sub = [
      if (('${p['student'] ?? ''}').isNotEmpty && p['student'] != null) '${p['student']}',
      if (p['session'] != null) '${p['term'] ?? ''} ${p['session']}'.trim(),
      'Tries ${p['attempts']}/${p['max_attempts']}',
    ].join('  |  ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        margin: EdgeInsets.zero,
        color: sel ? cs.primaryContainer : null,
        child: ListTile(
          onLongPress: removable ? () => setState(() => _picked.add(pin)) : null,
          onTap: _picked.isNotEmpty
              ? (removable ? () => setState(() => sel ? _picked.remove(pin) : _picked.add(pin)) : null)
              : () async {
                  await Clipboard.setData(ClipboardData(text: pin));
                  if (mounted) _say('PIN copied.');
                },
          title: Text(pin, style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
          subtitle: Text(sub),
          trailing: Text(_pinLabel(status), style: TextStyle(color: _pinColor(status), fontWeight: FontWeight.w700, fontSize: 12)),
        ),
      ),
    );
  }
}

class _GenerateForm extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> sessions, terms;
  final int? session, term;
  const _GenerateForm({required this.sessions, required this.terms, this.session, this.term});

  @override
  ConsumerState<_GenerateForm> createState() => _GenerateFormState();
}

class _GenerateFormState extends ConsumerState<_GenerateForm> {
  final _qty = TextEditingController(text: '50');
  int? _session, _term;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _term = widget.term;
  }

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _termsHere => widget.terms.where((t) => (t['session_id'] as num?)?.toInt() == _session).toList();

  Future<void> _go() async {
    final n = int.tryParse(_qty.text.trim()) ?? 0;
    if (n < 1 || n > 1000) return setState(() => _error = 'Enter a quantity between 1 and 1000.');
    if (_session == null || _term == null) return setState(() => _error = 'Choose the session and term.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'pins/generate', body: {
        'quantity': n,
        'session_id': _session,
        'term_id': _term,
      }) as Map);
      if (!mounted) return;
      Navigator.of(context).pop(((d['pins'] as List?) ?? const []).map((e) => '$e').toList());
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not generate. Check your connection and try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Generate result PINs', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          if (_error != null) ErrorBox(_error!),
          TextField(
            controller: _qty,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'How many PINs (1 to 1000)'),
          ),
          const SizedBox(height: 4),
          PickField<int>(
            value: _session,
            decoration: const InputDecoration(labelText: 'Session'),
            items: [for (final s in widget.sessions) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
            onChanged: (v) => setState(() {
              _session = v;
              _term = null;
            }),
          ),
          PickField<int>(
            value: _term,
            decoration: const InputDecoration(labelText: 'Term'),
            items: [for (final t in _termsHere) DropdownMenuItem(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
            onChanged: (v) => setState(() => _term = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _go,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Generate'),
            ),
          ),
        ]),
      ),
    );
  }
}

class _NewPinsDialog extends StatefulWidget {
  final List<String> pins;
  const _NewPinsDialog(this.pins);

  @override
  State<_NewPinsDialog> createState() => _NewPinsDialogState();
}

class _NewPinsDialogState extends State<_NewPinsDialog> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.pins.length;
    return AlertDialog(
      title: Text('$n new PIN${n == 1 ? '' : 's'}'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final p in widget.pins)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: SelectableText(p, style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1.5)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.pins.join('\n')));
            if (mounted) setState(() => _copied = true);
          },
          child: Text(_copied ? 'Copied' : 'Copy all'),
        ),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
      ],
    );
  }
}
