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

Widget _pnHeader(BuildContext context, String title, String subtitle, {Widget? trailing, VoidCallback? onBack, IconData back = Icons.arrow_back}) {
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
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
              child: SizedBox(width: 44, height: 44, child: Icon(back, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              if (subtitle.isNotEmpty) Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          if (trailing != null) trailing,
        ]),
      ),
    ),
  );
}

String _grp(num v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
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
    final made = await showAppSheet<List<String>>(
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

  Future<void> _deleteOne(String pin) async {
    setState(() {
      _picked
        ..clear()
        ..add(pin);
    });
    await _deleteSelected();
  }

  Widget _statTile(ColorScheme cs, String k, IconData icon) {
    final c = _pinColor(k);
    return Expanded(
      child: Container(
        margin: EdgeInsets.only(right: k == 'exhausted' ? 0 : 8),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(_grp((_counts[k] as num?) ?? 0), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: c))),
          Text(_pinLabel(k), style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final selecting = _picked.isNotEmpty;
    return Scaffold(
      body: Column(children: [
        _pnHeader(
          context,
          selecting ? '${_picked.length} selected' : 'Result PINs',
          selecting ? 'Tap available PINs to add or remove them.' : 'Manage and track result PINs.',
          back: selecting ? Icons.close : Icons.arrow_back,
          onBack: selecting ? () => setState(_picked.clear) : null,
          trailing: selecting
              ? Material(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _deleteSelected,
              child: SizedBox(width: 44, height: 44, child: Icon(Icons.delete_outline, color: Colors.white)),
            ),
          )
              : PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Colors.white),
                  onSelected: (v) {
                    if (v == 'refresh') _load();
                    if (v == 'select') {
                      final first = _pins.where((p) => '${p['status']}' == 'available').toList();
                      if (first.isEmpty) {
                        _say('There are no available PINs to select.');
                      } else {
                        setState(() => _picked.add('${first.first['pin']}'));
                      }
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'select', child: Text('Select PINs to delete')),
                    PopupMenuItem(value: 'refresh', child: Text('Refresh')),
                  ],
                ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              children: [
                if (_loading)
                  const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator()))
                else if (_error != null)
                  ErrorBox(_error!)
                else ...[
                  Row(children: [
                    _statTile(cs, 'available', Icons.confirmation_number_outlined),
                    _statTile(cs, 'used', Icons.layers_outlined),
                    _statTile(cs, 'taken', Icons.download_outlined),
                    _statTile(cs, 'exhausted', Icons.warning_amber_rounded),
                  ]),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _load(),
                    decoration: InputDecoration(
                      hintText: 'Search a PIN or student',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _load),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: PickCard<String>(
                        label: 'Show',
                        icon: Icons.tag,
                        value: _status,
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
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PickCard<int>(
                        label: 'Session',
                        icon: Icons.event_note_outlined,
                        value: _sessionFilter ?? 0,
                        items: [
                          const DropdownMenuItem(value: 0, child: Text('All sessions')),
                          for (final s in _sessions) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}')),
                        ],
                        onChanged: (v) {
                          _sessionFilter = (v == null || v == 0) ? null : v;
                          _load();
                        },
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text('${_grp(_total)} PIN${_total == 1 ? '' : 's'}', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
                  ),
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
        ),
        if (!_loading && _error == null && !selecting)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: FilledButton.icon(onPressed: _generate, icon: const Icon(Icons.add), label: const Text('Generate result PINs')),
            ),
          ),
      ]),
    );
  }

  Widget _pinTile(Map<String, dynamic> p, ColorScheme cs, TextTheme tt) {
    final pin = '${p['pin']}';
    final status = '${p['status']}';
    final removable = status == 'available';
    final sel = _picked.contains(pin);
    final c = _pinColor(status);
    final sub = [
      if (('${p['student'] ?? ''}').isNotEmpty && p['student'] != null) '${p['student']}',
      if (p['session'] != null) '${p['term'] ?? ''} ${p['session']}'.trim(),
      'Tries ${p['attempts']}/${p['max_attempts']}',
    ].join('  ·  ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: sel ? cs.primary.withValues(alpha: 0.10) : cs.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onLongPress: removable ? () => setState(() => _picked.add(pin)) : null,
          onTap: _picked.isNotEmpty
              ? (removable ? () => setState(() => sel ? _picked.remove(pin) : _picked.add(pin)) : null)
              : () async {
                  await Clipboard.setData(ClipboardData(text: pin));
                  if (mounted) _say('PIN copied.');
                },
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: sel ? cs.primary : cs.outlineVariant.withValues(alpha: 0.6), width: sel ? 2 : 1),
            ),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                child: Icon(sel ? Icons.check : Icons.vpn_key_outlined, color: cs.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(pin, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: 1.2)),
                  Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                child: Text(_pinLabel(status), style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 11)),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, color: cs.onSurfaceVariant),
                onSelected: (v) async {
                  if (v == 'copy') {
                    await Clipboard.setData(ClipboardData(text: pin));
                    if (mounted) _say('PIN copied.');
                  } else if (v == 'select') {
                    setState(() => _picked.add(pin));
                  } else if (v == 'delete') {
                    _deleteOne(pin);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'copy', child: Text('Copy PIN')),
                  if (removable) const PopupMenuItem(value: 'select', child: Text('Select')),
                  if (removable) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ]),
          ),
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
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
              child: Icon(Icons.confirmation_number_outlined, color: cs.primary, size: 32),
            ),
          ),
          const SizedBox(height: 12),
          Text('Generate result PINs', textAlign: TextAlign.center, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text('Create PINs for a session and term.', textAlign: TextAlign.center, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          if (_error != null) ErrorBox(_error!),
          TextField(
            controller: _qty,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'How many PINs (1 to 1000) *', prefixIcon: Icon(Icons.tag)),
          ),
          const SizedBox(height: 10),
          PickCard<int>(
            label: 'Session *',
            icon: Icons.event_note_outlined,
            value: _session,
            items: [for (final s in widget.sessions) DropdownMenuItem(value: (s['id'] as num).toInt(), child: Text('${s['name']}'))],
            onChanged: (v) => setState(() {
              _session = v;
              _term = null;
            }),
          ),
          const SizedBox(height: 10),
          PickCard<int>(
            label: 'Term *',
            icon: Icons.layers_outlined,
            value: _term,
            items: [for (final t in _termsHere) DropdownMenuItem(value: (t['id'] as num).toInt(), child: Text('${t['name']}'))],
            onChanged: (v) => setState(() => _term = v),
          ),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Cancel'))),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : _go,
                icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
                label: const Text('Generate'),
              ),
            ),
          ]),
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
