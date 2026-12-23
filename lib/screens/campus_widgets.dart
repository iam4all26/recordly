import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'widgets.dart';

/// Shared by the Hostel and Library screens.
String campusMsg(Object e, String fallback) =>
    e is ApiException ? (e.isNetwork ? 'No connection. Check your internet and try again.' : e.message) : fallback;

List<Map<String, dynamic>> campusList(dynamic v) =>
    ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

const _campusMon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "2026-01-05" -> "5 Jan 2026"
String campusDate(dynamic v) {
  final s = '$v';
  if (s.length < 10) return s;
  final m = int.tryParse(s.substring(5, 7)) ?? 1;
  return '${int.tryParse(s.substring(8, 10)) ?? 0} ${_campusMon[(m < 1 || m > 12) ? 0 : m - 1]} ${s.substring(0, 4)}';
}

String campusIso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Search box plus a short list of active students. Calls [onChanged] with the student picked (or null when cleared).
/// [path] is the API path that lists students ("hostel/students" or "library/students"); when the reply has a class list a class filter is shown.
class CampusStudentPicker extends ConsumerStatefulWidget {
  final String path;
  final Map<String, dynamic>? selected;
  final ValueChanged<Map<String, dynamic>?> onChanged;
  const CampusStudentPicker({super.key, required this.path, required this.selected, required this.onChanged});

  @override
  ConsumerState<CampusStudentPicker> createState() => _CampusStudentPickerState();
}

class _CampusStudentPickerState extends ConsumerState<CampusStudentPicker> {
  final _q = TextEditingController();
  Timer? _timer;
  List<Map<String, dynamic>> _students = [], _classes = [];
  int? _classId;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('GET', widget.path, query: {
        if (_q.text.trim().isNotEmpty) 'q': _q.text.trim(),
        if (_classId != null) 'class_id': _classId,
      }) as Map);
      _students = campusList(d['students']);
      if (d['classes'] != null) _classes = campusList(d['classes']);
    } catch (e) {
      _error = campusMsg(e, 'Could not load students.');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _typed(String _) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 350), _load);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sel = widget.selected;
    if (sel != null) {
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cs.primary.withValues(alpha: 0.5)),
        ),
        child: Row(children: [
          Icon(Icons.person, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${sel['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
              Text([if ('${sel['reg_number']}'.isNotEmpty) '${sel['reg_number']}', if ('${sel['class_name']}'.isNotEmpty) '${sel['class_name']}'].join('  |  '),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ]),
          ),
          IconButton(tooltip: 'Change student', icon: const Icon(Icons.close), onPressed: () => widget.onChanged(null)),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_classes.isNotEmpty) ...[
        PickField<int>(
          value: _classId,
          decoration: const InputDecoration(labelText: 'Class (optional)'),
          onClear: () {
            _classId = null;
            _load();
          },
          items: [for (final c in _classes) DropdownMenuItem<int>(value: (c['id'] as num).toInt(), child: Text('${c['name']}'))],
          onChanged: (v) {
            setState(() => _classId = v);
            _load();
          },
        ),
        const SizedBox(height: 10),
      ],
      TextField(
        controller: _q,
        onChanged: _typed,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(labelText: 'Search by name or reg number', prefixIcon: Icon(Icons.search)),
      ),
      const SizedBox(height: 8),
      if (_error != null) ErrorBox(_error!),
      if (_loading)
        const Padding(padding: EdgeInsets.all(14), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))))
      else if (_students.isEmpty && _error == null)
        Padding(padding: const EdgeInsets.all(14), child: Center(child: Text('No students found.', style: TextStyle(color: cs.onSurfaceVariant))))
      else
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 230),
          child: ListView(shrinkWrap: true, children: [
            for (final s in _students)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: Icon(Icons.person_outline, color: cs.primary),
                title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([if ('${s['reg_number']}'.isNotEmpty) '${s['reg_number']}', if ('${s['class_name']}'.isNotEmpty) '${s['class_name']}'].join('  |  ')),
                onTap: () => widget.onChanged(s),
              ),
          ]),
        ),
    ]);
  }
}
