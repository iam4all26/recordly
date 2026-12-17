import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

class AdminLeavesScreen extends ConsumerStatefulWidget {
  const AdminLeavesScreen({super.key});

  @override
  ConsumerState<AdminLeavesScreen> createState() => _AdminLeavesScreenState();
}

class _AdminLeavesScreenState extends ConsumerState<AdminLeavesScreen> {
  String _status = 'pending';
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  int? _busyId;
  int? _openId;
  String? _error;
  String _q = '';
  String _type = '';
  List<Map<String, dynamic>> _sessions = [], _terms = [];
  int? _sid, _tid;

  AppController get _ctrl => ref.read(appProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    setState(() {
      if (!quiet) _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'admin/leaves', query: {'status': 'all', if (_sid != null) 'session_id': _sid, if (_tid != null) 'term_id': _tid}) as Map);
      _rows = ((d['leaves'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _sessions = ((d['sessions'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _terms = ((d['terms'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _sid = (d['session_id'] as num?)?.toInt();
      _tid = (d['term_id'] as num?)?.toInt();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _review(Map<String, dynamic> r, String action) async {
    final approve = action == 'approve';
    final tone = approve ? const Color(0xFF12A150) : const Color(0xFFD64545);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
              child: Icon(approve ? Icons.check : Icons.close, color: Colors.white, size: 30),
            ),
            const SizedBox(height: 12),
            Text(approve ? 'Approve leave?' : 'Reject leave?', style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text('${r['staff_name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Text('${r['leave_type']}', style: Theme.of(c).textTheme.bodyMedium),
            Text('${r['start_date']} to ${r['end_date']}', style: Theme.of(c).textTheme.bodyMedium),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: tone, foregroundColor: Colors.white),
                  onPressed: () => Navigator.pop(c, true),
                  child: Text(approve ? 'Approve' : 'Reject'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    setState(() {
      _busyId = (r['id'] as num).toInt();
      _error = null;
    });
    try {
      await _ctrl.authed('POST', 'admin/leaves/review', body: {'leave_id': r['id'], 'action': action});
      await _load(quiet: true);
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busyId = null);
  }

  Color _statusColor(String s) => s == 'approved'
      ? const Color(0xFF12A150)
      : (s == 'rejected' ? const Color(0xFFD64545) : const Color(0xFFF08A00));

  String _ini(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  int _count(String s) => _rows.where((r) => (r['status'] ?? '') == s).length;

  Widget _header(BuildContext context) {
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
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Leave Requests', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                Text('Manage staff leave requests', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.event_available_outlined, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, String key, String label) {
    final cs = Theme.of(context).colorScheme;
    final on = _status == key;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() {
          _status = key;
          _openId = null;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? cs.primary : Colors.transparent, borderRadius: BorderRadius.circular(14)),
          child: Text('$label (${_count(key)})', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: on ? cs.onPrimary : cs.onSurface)),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> r) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final status = (r['status'] ?? '').toString();
    final pending = status == 'pending';
    final color = _statusColor(status);
    final label = status.isEmpty ? '' : status[0].toUpperCase() + status.substring(1);
    final id = (r['id'] as num).toInt();
    final open = _openId == id;
    final reason = (r['reason'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => setState(() => _openId = open ? null : id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: cs.primary.withValues(alpha: 0.12),
                child: Text(_ini('${r['staff_name']}'), style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${r['staff_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text('${r['leave_type']}', style: t.bodySmall),
                ]),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (status == 'approved') Icon(Icons.check, size: 13, color: color),
                  if (status == 'approved') const SizedBox(width: 3),
                  Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.calendar_month_outlined, size: 17, color: cs.primary),
              const SizedBox(width: 6),
              Expanded(child: Text('${r['start_date']} to ${r['end_date']}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: open ? 15 : 13))),
            ]),
            if (reason.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(reason, maxLines: open ? null : 1, overflow: open ? TextOverflow.visible : TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(fontSize: open ? 15 : 13)),
            ],
            if (pending && open) ...[
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFD64545), side: const BorderSide(color: Color(0xFFD64545))),
                    onPressed: _busyId != null ? null : () => _review(r, 'reject'),
                    icon: const Icon(Icons.close, size: 20),
                    label: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busyId != null ? null : () => _review(r, 'approve'),
                    icon: _busyId == id ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check, size: 20),
                    label: const Text('Approve'),
                  ),
                ),
              ]),
            ],
            if (pending && !open)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('Tap to review', style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant))),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final q = _q.toLowerCase();
    final types = <String>{for (final r in _rows) '${r['leave_type']}'}.toList()..sort();
    final shown = _rows.where((r) {
      if ((r['status'] ?? '') != _status) return false;
      if (_type.isNotEmpty && '${r['leave_type']}' != _type) return false;
      if (q.isEmpty) return true;
      return '${r['staff_name']} ${r['leave_type']}'.toLowerCase().contains(q);
    }).toList();
    return Scaffold(
      body: Column(children: [
        _header(context),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
          child: PeriodBar(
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
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6))),
          child: Row(children: [
            _tab(context, 'pending', 'Pending'),
            _tab(context, 'approved', 'Approved'),
            _tab(context, 'rejected', 'Rejected'),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Row(children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _q = v.trim()),
                decoration: const InputDecoration(hintText: 'Search staff or leave type...', prefixIcon: Icon(Icons.search)),
              ),
            ),
            const SizedBox(width: 10),
            PopupMenuButton<String>(
              tooltip: 'Filter by leave type',
              onSelected: (v) => setState(() => _type = v),
              itemBuilder: (_) => [
                CheckedPopupMenuItem(value: '', checked: _type.isEmpty, child: const Text('All types')),
                for (final ty in types) CheckedPopupMenuItem(value: ty, checked: _type == ty, child: Text(ty)),
              ],
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: _type.isEmpty ? cs.surface : cs.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                ),
                child: Icon(Icons.filter_alt_outlined, color: cs.primary),
              ),
            ),
          ]),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: ErrorBox(_error!)),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : SwipeTabs(index: const ['pending', 'approved', 'rejected'].indexOf(_status), count: 3, onChanged: (i) => setState(() => _status = const ['pending', 'approved', 'rejected'][i]), child: RefreshIndicator(
                  onRefresh: _load,
                  child: shown.isEmpty
                      ? ListView(children: [
                          Padding(
                            padding: const EdgeInsets.all(40),
                            child: Column(children: [
                              AccentIcon(Icons.event_available, color: cs.primary, size: 64),
                              const SizedBox(height: 14),
                              Text('No requests here.', style: t.titleMedium),
                            ]),
                          ),
                        ])
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                          itemCount: shown.length,
                          itemBuilder: (c, i) => _card(context, shown[i]),
                        ),
                )),
        ),
      ]),
    );
  }
}
