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

  Future<void> _load() async {
    setState(() {
      _loading = true;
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
      await _load();
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Check your connection.';
    }
    if (mounted) setState(() => _busyId = null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Leave requests')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<String>(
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
        if (_error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: ErrorBox(_error!)),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _rows.isEmpty
                      ? ListView(children: const [Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No requests here.')))])
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _rows.length,
                          itemBuilder: (c, i) {
                            final r = _rows[i];
                            final pending = r['status'] == 'pending';
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${r['staff_name']}', style: Theme.of(c).textTheme.titleMedium),
                                  const SizedBox(height: 4),
                                  Text('${r['leave_type']}: ${r['start_date']} to ${r['end_date']}'),
                                  if ((r['reason'] ?? '').toString().isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text('${r['reason']}'),
                                  ],
                                  if (pending) ...[
                                    const SizedBox(height: 10),
                                    Row(children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _busyId != null ? null : () => _review(r, 'reject'),
                                          child: const Text('Reject'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: FilledButton(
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
                            );
                          },
                        ),
                ),
        ),
      ]),
    );
  }
}
