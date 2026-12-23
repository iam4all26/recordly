import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'rk_kit.dart' show RkHeader, RkCard;
import 'widgets.dart';

Color _leaveColor(String s) {
  switch (s) {
    case 'approved':
      return Colors.green.shade600;
    case 'rejected':
      return Colors.red.shade600;
    default:
      return Colors.orange.shade700;
  }
}

String _leaveLabel(String s) {
  switch (s) {
    case 'approved':
      return 'Approved';
    case 'rejected':
      return 'Rejected';
    default:
      return 'Pending';
  }
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class LeaveScreen extends ConsumerStatefulWidget {
  const LeaveScreen({super.key});

  @override
  ConsumerState<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends ConsumerState<LeaveScreen> {
  List<String> _types = [];
  List<Map<String, dynamic>> _leaves = [];
  bool _hasPending = false;
  List<Map<String, dynamic>> _sessions = [], _terms = [];
  int? _sid, _tid;
  bool _loading = true;
  String? _error;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.cachedGet('leave', query: {if (_sid != null) 'session_id': _sid, if (_tid != null) 'term_id': _tid}) as Map);
      _types = ((d['leave_types'] as List?) ?? const []).map((e) => '$e').toList();
      _leaves = ((d['leaves'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _hasPending = d['has_pending'] == true;
      _sessions = ((d['sessions'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _terms = ((d['terms'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _sid = (d['session_id'] as num?)?.toInt();
      _tid = (d['term_id'] as num?)?.toInt();
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _newRequest() async {
    final done = await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LeaveForm(types: _types),
    );
    if (done == true) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
              content: Text('Leave request submitted. It is awaiting admin approval.')));
      }
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: (_loading || _error != null || _hasPending)
          ? null
          : FloatingActionButton.extended(
              onPressed: _newRequest,
              icon: const Icon(Icons.add),
              label: const Text('Request leave'),
            ),
      body: Column(children: [
        RkHeader('My leave', subtitle: 'Your leave requests this term', trailing: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Icons.beach_access_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
        )),
        Expanded(child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            PeriodBar(
              sessions: _sessions,
              terms: _terms,
              sessionId: _sid,
              termId: _tid,
              onChanged: (sid, tid) {
                _sid = sid;
                _tid = tid;
                _load();
              },
            ),
            if (_sessions.isNotEmpty) const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              ErrorBox(_error!)
            else ...[
              if (_hasPending)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: ErrorBox(
                      'You have a leave request waiting for review. You can send a new one after it is processed.'),
                ),
              if (_leaves.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: Center(child: Text('You have no leave requests in this term.')),
                )
              else
                for (final l in _leaves) _LeaveCard(l),
            ],
          ],
        ),
      )),
      ]),
    );
  }
}

class _LeaveCard extends StatelessWidget {
  final Map<String, dynamic> l;
  const _LeaveCard(this.l);

  @override
  Widget build(BuildContext context) {
    final s = (l['status'] ?? 'pending').toString();
    final c = _leaveColor(s);
    return RkCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('${l['leave_type']}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(_leaveLabel(s),
                  style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            Icon(Icons.date_range, size: 18, color: Theme.of(context).colorScheme.outline),
            const SizedBox(width: 6),
            Text('${l['start_date']}  to  ${l['end_date']}',
                style: Theme.of(context).textTheme.bodyMedium),
          ]),
          const SizedBox(height: 6),
          Text('${l['reason']}', style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }
}

class _LeaveForm extends ConsumerStatefulWidget {
  final List<String> types;
  const _LeaveForm({required this.types});

  @override
  ConsumerState<_LeaveForm> createState() => _LeaveFormState();
}

class _LeaveFormState extends ConsumerState<_LeaveForm> {
  String? _type;
  DateTime? _start;
  DateTime? _end;
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = start ? today : (_start ?? today);
    final init = (start ? _start : _end) ?? first;
    final d = await showDatePicker(
      context: context,
      initialDate: init.isBefore(first) ? first : init,
      firstDate: first,
      lastDate: today.add(const Duration(days: 730)),
    );
    if (d == null) return;
    setState(() {
      if (start) {
        _start = d;
        if (_end != null && _end!.isBefore(d)) _end = d;
      } else {
        _end = d;
      }
    });
  }

  Future<void> _submit() async {
    if (_type == null || _start == null || _end == null || _reason.text.trim().isEmpty) {
      setState(() => _error = 'All fields are required.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('POST', 'leave/request', body: {
        'leave_type': _type,
        'start_date': _ymd(_start!),
        'end_date': _ymd(_end!),
        'reason': _reason.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Request leave', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          PickField<String>(
            value: _type,
            decoration: const InputDecoration(labelText: 'Leave type'),
            items: [for (final t in widget.types) DropdownMenuItem(value: t, child: Text(t))],
            onChanged: (v) => setState(() => _type = v),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pick(true),
                icon: const Icon(Icons.event),
                label: Text(_start == null ? 'Start date' : _ymd(_start!)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pick(false),
                icon: const Icon(Icons.event),
                label: Text(_end == null ? 'End date' : _ymd(_end!)),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            maxLines: 3,
            maxLength: 2000,
            decoration: const InputDecoration(labelText: 'Reason'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            ErrorBox(_error!),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Submit request'),
            ),
          ),
        ]),
      ),
    );
  }
}
