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
  String? _error;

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
      final d = Map<String, dynamic>.from(
          await _ctrl.authed('GET', 'admin/leaves', query: {'status': _status}) as Map);
      _rows = ((d['leaves'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not load. Check your connection.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _review(Map<String, dynamic> r, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(action == 'approve' ? 'Approve leave?' : 'Reject leave?'),
        content: Text('${r['staff_name']}\n${r['leave_type']}: ${r['start_date']} to ${r['end_date']}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action == 'approve' ? 'Approve' : 'Reject')),
        ],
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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Leave requests')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'pending', label: Text('Pending')),
                ButtonSegment(value: 'approved', label: Text('Approved')),
                ButtonSegment(value: 'rejected', label: Text('Rejected')),
              ],
              selected: {_status},
              onSelectionChanged: (s) {
                _status = s.first;
                _load();
              },
            ),
          ),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: ErrorBox(_error!)),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _rows.isEmpty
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
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: _rows.length,
                          itemBuilder: (c, i) {
                            final r = _rows[i];
                            final status = (r['status'] ?? '').toString();
                            final pending = status == 'pending';
                            final color = _statusColor(status);
                            final label = status.isEmpty ? '' : status[0].toUpperCase() + status.substring(1);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      PersonAvatar(name: '${r['staff_name']}', radius: 22),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                          Text('${r['staff_name']}',
                                              style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                                          Text('${r['leave_type']}', style: t.bodySmall),
                                        ]),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: color.withValues(alpha: 0.13),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(label,
                                            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
                                      ),
                                    ]),
                                    const SizedBox(height: 12),
                                    Row(children: [
                                      Icon(Icons.date_range, size: 18, color: cs.outline),
                                      const SizedBox(width: 6),
                                      Text('${r['start_date']} to ${r['end_date']}'),
                                    ]),
                                    if ((r['reason'] ?? '').toString().isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text('${r['reason']}', style: t.bodyMedium),
                                    ],
                                    if (pending) ...[
                                      const SizedBox(height: 12),
                                      Row(children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                                            onPressed: _busyId != null ? null : () => _review(r, 'reject'),
                                            child: const Text('Reject'),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: FilledButton(
                                            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                                            onPressed: _busyId != null ? null : () => _review(r, 'approve'),
                                            child: _busyId == r['id']
                                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                                : const Text('Approve'),
                                          ),
                                        ),
                                      ]),
                                    ],
                                  ]),
                                ),
                              ),
                            );
                          },
                        ),
                ),
        ),
      ]),
    );
  }
}
