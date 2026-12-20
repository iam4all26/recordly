import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Standard header: back tile, title, subtitle and a large faint icon.
Widget _glHeader(BuildContext context, String title, String subtitle, IconData icon) {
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
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Icon(icon, size: 44, color: Colors.white.withValues(alpha: 0.30)),
          const SizedBox(width: 8),
        ]),
      ),
    ),
  );
}

/// Security gate log: who came in or went out on a day, why, and who logged it.
class GateLogScreen extends ConsumerStatefulWidget {
  const GateLogScreen({super.key});

  @override
  ConsumerState<GateLogScreen> createState() => _GateLogScreenState();
}

class _GateLogScreenState extends ConsumerState<GateLogScreen> {
  DateTime _date = DateTime.now();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _counts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String _label(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(
          await ref.read(appProvider.notifier).authed('GET', 'gate/history', query: {'date': _ymd(_date)}) as Map);
      _rows = ((d['entries'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      _counts = Map<String, dynamic>.from((d['counts'] as Map?) ?? const {});
    } on ApiException catch (e) {
      _error = e.isNetwork ? 'No connection. Check your internet and try again.' : e.message;
    } catch (_) {
      _error = 'Could not load. Please try again.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pick() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now());
    if (d == null) return;
    _date = d;
    _load();
  }

  void _shift(int days) {
    final n = _date.add(Duration(days: days));
    if (n.isAfter(DateTime.now())) return;
    _date = n;
    _load();
  }

  Widget _stat(String label, String value, Color color) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Column(children: [
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
          Text(label, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ]),
      ),
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final cs = Theme.of(context).colorScheme;
    final out = r['direction'] == 'out';
    final type = '${r['type']}';
    final id = (r['person_id'] as num?)?.toInt();
    final color = out ? Colors.red.shade700 : Colors.green.shade700;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (type == 'visitor')
          CircleAvatar(radius: 22, backgroundColor: Colors.orange.withValues(alpha: 0.15), child: Icon(Icons.person, color: Colors.orange.shade800))
        else
          PersonAvatar(name: '${r['name']}', radius: 22, studentId: type == 'student' ? id : null, staffId: type == 'staff' ? id : null),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('${type[0].toUpperCase()}${type.substring(1)}  |  ${r['identifier']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            if ('${r['reason']}'.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('${r['reason']}', style: const TextStyle(fontSize: 13)),
            ],
            const SizedBox(height: 4),
            Text('Logged by ${r['logged_by']}', style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${r['time']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(out ? Icons.logout : Icons.login, size: 13, color: color),
              const SizedBox(width: 4),
              Text(out ? 'Exiting' : 'Entering', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color)),
            ]),
          ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(children: [
        _glHeader(context, 'Security gate', 'Who came in and went out', Icons.security),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
              Container(
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                ),
                child: Row(children: [
                  IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
                  Expanded(
                    child: InkWell(
                      onTap: _pick,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.calendar_today, size: 18, color: cs.primary),
                          const SizedBox(width: 8),
                          Text(_label(_date), style: const TextStyle(fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ),
                  ),
                  IconButton(onPressed: _ymd(_date) == _ymd(DateTime.now()) ? null : () => _shift(1), icon: const Icon(Icons.chevron_right)),
                ]),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
              else if (_error != null) ...[
                ErrorBox(_error!),
                const SizedBox(height: 10),
                OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again')),
              ] else ...[
                Row(children: [
                  _stat('Total', '${_counts['total'] ?? 0}', cs.primary),
                  const SizedBox(width: 10),
                  _stat('Entering', '${_counts['in'] ?? 0}', Colors.green.shade700),
                  const SizedBox(width: 10),
                  _stat('Exiting', '${_counts['out'] ?? 0}', Colors.red.shade700),
                ]),
                const SizedBox(height: 12),
                if (_rows.isEmpty)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No movement records found for this date.')))
                else
                  for (final r in _rows) _row(r),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}
