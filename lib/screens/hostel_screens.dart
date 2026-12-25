import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'campus_widgets.dart';
import 'fees_screen.dart' show naira;
import 'rk_kit.dart';
import 'widgets.dart';

/// Hostel: blocks and rooms, and which student sleeps in which room (website: hostel/rooms.php and hostel/allocate.php). Admin only.
class HostelScreen extends ConsumerStatefulWidget {
  const HostelScreen({super.key});

  @override
  ConsumerState<HostelScreen> createState() => _HostelScreenState();
}

class _HostelScreenState extends ConsumerState<HostelScreen> {
  List<Map<String, dynamic>> _blocks = [], _allocs = [];
  int _tab = 0;
  bool _loading = true, _busy = false;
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
      final d = Map<String, dynamic>.from(await _ctrl.authed('GET', 'hostel/overview') as Map);
      _blocks = campusList(d['blocks']);
      _allocs = campusList(d['allocations']);
    } catch (e) {
      _error = campusMsg(e, 'Could not load the hostel.');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _post(String path, Map<String, dynamic> body, {String fallback = 'Could not save.'}) async {
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await _ctrl.authed('POST', path, body: body) as Map);
      _say('${d['message'] ?? 'Done.'}');
      await _load();
    } catch (e) {
      _say(campusMsg(e, fallback));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _addBlock({Map<String, dynamic>? edit}) async {
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BlockSheet(edit: edit),
    );
    if (r != null) await _post('hostel/blocks/save', r);
  }

  Future<void> _editRoom(Map<String, dynamic> room, int blockId) async {
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RoomSheet(blocks: _blocks, edit: room, editBlockId: blockId),
    );
    if (r != null) await _post('hostel/rooms/save', r);
  }

  Future<void> _addRoom() async {
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RoomSheet(blocks: _blocks),
    );
    if (r != null) await _post('hostel/rooms/save', r);
  }

  Future<void> _deleteRoom(Map<String, dynamic> r) async {
    final ok = await rkConfirm(context,
        title: 'Delete room ${r['room_number']}?',
        text: 'The room is removed. A room that still has students in it cannot be deleted.',
        action: 'Delete',
        icon: Icons.delete_outline,
        danger: true);
    if (ok) await _post('hostel/rooms/delete', {'id': r['id']});
  }

  Future<void> _allocate({int? roomId}) async {
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AllocateSheet(blocks: _blocks, roomId: roomId),
    );
    if (r != null) await _post('hostel/allocate', r, fallback: 'Could not give the room.');
  }

  Future<void> _vacate(Map<String, dynamic> a) async {
    final ok = await rkConfirm(context,
        title: 'Vacate ${a['student']}?',
        text: 'The student leaves room ${a['room_number']} (${a['hostel']}).',
        action: 'Vacate',
        icon: Icons.logout,
        danger: true);
    if (ok) await _post('hostel/vacate', {'id': a['id']}, fallback: 'Could not vacate.');
  }

  Widget _roomRow(Map<String, dynamic> r, int blockId) {
    final cs = Theme.of(context).colorScheme;
    final cap = (r['capacity'] as num).toInt();
    final occ = (r['occupied'] as num).toInt();
    final full = occ >= cap;
    final fee = (r['fee_per_term'] as num).toDouble();
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: full ? null : () => _allocate(roomId: (r['id'] as num).toInt()),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          RkTile(Icons.meeting_room_outlined, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Room ${r['room_number']}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('$occ of $cap beds${fee > 0 ? '  |  ${naira(fee)} per term' : ''}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(minHeight: 6, value: cap == 0 ? 0 : (occ / cap).clamp(0.0, 1.0), color: full ? Colors.red.shade600 : null),
              ),
            ]),
          ),
          const SizedBox(width: 6),
          RkPill(full ? 'Full' : 'Open', full ? Colors.red.shade700 : Colors.green.shade700),
          IconButton(tooltip: 'Edit room', icon: const Icon(Icons.edit_outlined), onPressed: _busy ? null : () => _editRoom(r, blockId)),
          IconButton(tooltip: 'Delete room', icon: Icon(Icons.delete_outline, color: Colors.red.shade700), onPressed: _busy ? null : () => _deleteRoom(r)),
        ]),
      ),
    );
  }

  Widget _blockCard(Map<String, dynamic> b) {
    final cs = Theme.of(context).colorScheme;
    final rooms = campusList(b['rooms']);
    return RkCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${b['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
          RkPill('${b['type']}', cs.primary),
          IconButton(tooltip: 'Edit block', icon: const Icon(Icons.edit_outlined), onPressed: _busy ? null : () => _addBlock(edit: b)),
        ]),
        const SizedBox(height: 2),
        Text('${b['occupied']} of ${b['capacity']} beds taken  |  ${rooms.length} ${rooms.length == 1 ? 'room' : 'rooms'}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        const SizedBox(height: 6),
        if (rooms.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('No rooms yet. Add one with the Add room button.', style: TextStyle(color: cs.onSurfaceVariant)))
        else
          for (final r in rooms) _roomRow(r, (b['id'] as num).toInt()),
      ]),
    );
  }

  Widget _roomsTab() {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: _busy ? null : _addBlock, icon: const Icon(Icons.apartment), label: const Text('Add block'))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton.icon(onPressed: _busy || _blocks.isEmpty ? null : _addRoom, icon: const Icon(Icons.add), label: const Text('Add room'))),
      ]),
      const SizedBox(height: 14),
      if (_blocks.isEmpty) const RkEmpty('No hostel blocks yet. Add a block, then add its rooms.', icon: Icons.hotel_outlined) else ..._blocks.map(_blockCard),
    ]);
  }

  Widget _studentsTab() {
    final cs = Theme.of(context).colorScheme;
    final hasRoom = _blocks.any((b) => campusList(b['rooms']).isNotEmpty);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
      SizedBox(
        width: double.infinity,
        height: 50,
        child: FilledButton.icon(onPressed: _busy || !hasRoom ? null : () => _allocate(), icon: const Icon(Icons.bed_outlined), label: const Text('Give a student a room')),
      ),
      const SizedBox(height: 14),
      if (_allocs.isEmpty)
        const RkEmpty('No student has a room yet.', icon: Icons.bed_outlined)
      else
        for (final a in _allocs)
          RkCard(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(children: [
              RkTile(Icons.person_outline, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${a['student']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text([if ('${a['reg_number']}'.isNotEmpty) '${a['reg_number']}', '${a['hostel']}', 'Room ${a['room_number']}'].join('  |  '),
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ]),
              ),
              TextButton(onPressed: _busy ? null : () => _vacate(a), child: Text('Vacate', style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w700))),
            ]),
          ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(children: [
        RkHeader('Hostel',
            subtitle: 'Blocks, rooms and who sleeps where',
            trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.hotel_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            )),
        RkPillTabs(labels: const ['Rooms', 'Students'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : RefreshIndicator(onRefresh: _load, child: _tab == 0 ? _roomsTab() : _studentsTab()),
        ),
      ]),
    );
  }
}

Widget _sheetPad(BuildContext ctx, List<Widget> children) => Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
    );

class _BlockSheet extends StatefulWidget {
  final Map<String, dynamic>? edit;
  const _BlockSheet({this.edit});

  @override
  State<_BlockSheet> createState() => _BlockSheetState();
}

class _BlockSheetState extends State<_BlockSheet> {
  final _name = TextEditingController();
  String _type = 'Male';
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      _name.text = '${e['name']}';
      final t = '${e['type']}';
      if (['Male', 'Female', 'Mixed'].contains(t)) _type = t;
    }
  }

  void _save() {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Type the block name.');
      return;
    }
    Navigator.pop(context, {if (widget.edit != null) 'id': widget.edit!['id'], 'name': _name.text.trim(), 'type': _type});
  }

  @override
  Widget build(BuildContext context) {
    return _sheetPad(context, [
      RkSheetTop(Icons.apartment, widget.edit == null ? 'Add hostel block' : 'Edit hostel block', subtitle: 'A building such as Sardauna Hall'),
      const SizedBox(height: 14),
      TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Block name')),
      const SizedBox(height: 12),
      PickField<String>(
        value: _type,
        decoration: const InputDecoration(labelText: 'Type'),
        items: const [
          DropdownMenuItem(value: 'Male', child: Text('Male')),
          DropdownMenuItem(value: 'Female', child: Text('Female')),
          DropdownMenuItem(value: 'Mixed', child: Text('Mixed')),
        ],
        onChanged: (v) => setState(() => _type = v ?? 'Male'),
      ),
      if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
      const SizedBox(height: 16),
      RkButton(widget.edit == null ? 'Add block' : 'Save changes', icon: Icons.check, onPressed: _save),
    ]);
  }
}

class _RoomSheet extends StatefulWidget {
  final List<Map<String, dynamic>> blocks;
  final Map<String, dynamic>? edit;
  final int? editBlockId;
  const _RoomSheet({required this.blocks, this.edit, this.editBlockId});

  @override
  State<_RoomSheet> createState() => _RoomSheetState();
}

class _RoomSheetState extends State<_RoomSheet> {
  int? _block;
  final _num = TextEditingController();
  final _cap = TextEditingController(text: '4');
  final _fee = TextEditingController(text: '0');
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.blocks.length == 1) _block = (widget.blocks.first['id'] as num).toInt();
    final e = widget.edit;
    if (e != null) {
      _block = widget.editBlockId;
      _num.text = '${e['room_number']}';
      _cap.text = '${(e['capacity'] as num).toInt()}';
      final f = (e['fee_per_term'] as num).toDouble();
      _fee.text = f == f.roundToDouble() ? f.toStringAsFixed(0) : '$f';
    }
  }

  void _save() {
    final cap = int.tryParse(_cap.text.trim()) ?? 0;
    final fee = double.tryParse(_fee.text.trim().replaceAll(',', '')) ?? -1;
    if (_block == null) return setState(() => _error = 'Choose a hostel block.');
    if (_num.text.trim().isEmpty) return setState(() => _error = 'Type the room number.');
    if (cap < 1) return setState(() => _error = 'Capacity must be at least 1.');
    if (fee < 0) return setState(() => _error = 'Enter a valid fee.');
    Navigator.pop(context, {if (widget.edit != null) 'id': widget.edit!['id'], 'hostel_id': _block, 'room_number': _num.text.trim(), 'capacity': cap, 'fee': fee});
  }

  @override
  Widget build(BuildContext context) {
    return _sheetPad(context, [
      RkSheetTop(Icons.meeting_room_outlined, widget.edit == null ? 'Add room' : 'Edit room', subtitle: 'A room inside a hostel block'),
      const SizedBox(height: 14),
      PickField<int>(
        value: _block,
        decoration: const InputDecoration(labelText: 'Hostel block'),
        items: [for (final b in widget.blocks) DropdownMenuItem<int>(value: (b['id'] as num).toInt(), child: Text('${b['name']} (${b['type']})'))],
        onChanged: widget.edit != null ? null : (v) => setState(() => _block = v),
      ),
      const SizedBox(height: 12),
      TextField(controller: _num, decoration: const InputDecoration(labelText: 'Room number')),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(controller: _cap, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Beds'))),
        const SizedBox(width: 12),
        Expanded(child: TextField(controller: _fee, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Fee per term'))),
      ]),
      if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
      const SizedBox(height: 16),
      RkButton(widget.edit == null ? 'Add room' : 'Save changes', icon: Icons.check, onPressed: _save),
    ]);
  }
}

class _AllocateSheet extends StatefulWidget {
  final List<Map<String, dynamic>> blocks;
  final int? roomId;
  const _AllocateSheet({required this.blocks, this.roomId});

  @override
  State<_AllocateSheet> createState() => _AllocateSheetState();
}

class _AllocateSheetState extends State<_AllocateSheet> {
  Map<String, dynamic>? _student;
  int? _room;
  String? _error;

  @override
  void initState() {
    super.initState();
    _room = widget.roomId;
  }

  List<DropdownMenuItem<int>> _items() {
    final out = <DropdownMenuItem<int>>[];
    for (final b in widget.blocks) {
      for (final r in campusList(b['rooms'])) {
        final cap = (r['capacity'] as num).toInt();
        final occ = (r['occupied'] as num).toInt();
        if (occ >= cap && (r['id'] as num).toInt() != _room) continue;
        out.add(DropdownMenuItem<int>(value: (r['id'] as num).toInt(), child: Text('${b['name']}  |  Room ${r['room_number']}  ($occ/$cap)')));
      }
    }
    return out;
  }

  void _save() {
    if (_student == null) return setState(() => _error = 'Choose a student.');
    if (_room == null) return setState(() => _error = 'Choose a room.');
    Navigator.pop(context, {'student_id': _student!['id'], 'room_id': _room});
  }

  @override
  Widget build(BuildContext context) {
    return _sheetPad(context, [
      const RkSheetTop(Icons.bed_outlined, 'Give a room', subtitle: 'For the current session and term'),
      const SizedBox(height: 14),
      CampusStudentPicker(path: 'hostel/students', selected: _student, onChanged: (s) => setState(() => _student = s)),
      const SizedBox(height: 12),
      PickField<int>(
        value: _room,
        decoration: const InputDecoration(labelText: 'Room'),
        items: _items(),
        onChanged: (v) => setState(() => _room = v),
      ),
      if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
      const SizedBox(height: 16),
      RkButton('Give room', icon: Icons.check, onPressed: _save),
    ]);
  }
}
