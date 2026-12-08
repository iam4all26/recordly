import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'staff_idcards_screen.dart';
import 'widgets.dart';

/// Add or edit one staff member. Pops with a message when something was saved or changed.
class StaffFormScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? staff;
  final Map<String, dynamic> options;
  const StaffFormScreen({super.key, this.staff, required this.options});

  @override
  ConsumerState<StaffFormScreen> createState() => _StaffFormScreenState();
}

class _StaffFormScreenState extends ConsumerState<StaffFormScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _acctNo = TextEditingController();
  final _acctName = TextEditingController();
  String _gender = '';
  String _bank = '';
  String _emp = ''; // employment date, YYYY-MM-DD
  int _classId = 0;
  int _sectionId = 0;
  final Set<int> _roles = {};
  bool _busy = false;
  bool _dirty = false;
  bool _hidePass = true;
  bool _resolving = false;
  bool _printing = false;
  String? _photoUrl;
  String? _sigUrl;
  String? _message; // returned to the list when something already changed here

  bool get _isNew => widget.staff == null;
  Map<String, dynamic> get _s => widget.staff ?? const {};

  List<Map<String, dynamic>> _maps(dynamic v) =>
      ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  @override
  void initState() {
    super.initState();
    final s = _s;
    _name.text = '${s['name'] ?? ''}';
    _email.text = '${s['email'] ?? ''}';
    _phone.text = '${s['phone'] ?? ''}';
    _username.text = '${s['username'] ?? ''}';
    _acctNo.text = '${s['account_number'] ?? ''}';
    _acctName.text = '${s['account_name'] ?? ''}';
    _gender = '${s['gender'] ?? ''}';
    _bank = '${s['bank_name'] ?? ''}';
    _emp = '${s['employment_date'] ?? ''}'.replaceAll('null', '');
    _classId = (s['class_id'] as num?)?.toInt() ?? 0;
    _sectionId = (s['section_id'] as num?)?.toInt() ?? 0;
    for (final r in (s['role_ids'] as List?) ?? const []) {
      _roles.add((r as num).toInt());
    }
    _photoUrl = s['photo_url'] as String?;
    _sigUrl = s['signature_url'] as String?;
  }

  Future<void> _pickEmp() async {
    final now = DateTime.now();
    final cur = DateTime.tryParse(_emp);
    final d = await showDatePicker(
      context: context,
      initialDate: cur ?? now,
      firstDate: DateTime(1990),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: 'Employment date',
    );
    if (d == null) return;
    setState(() => _emp = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
    _touch();
  }

  String _empLabel() {
    final d = DateTime.tryParse(_emp);
    if (d == null) return 'Not set';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const w = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return '${w[d.weekday - 1]} ${d.day} ${m[d.month - 1]} ${d.year}';
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _username, _password, _acctNo, _acctName]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  void _touch() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return _snack('Enter the staff name.');
    if (_gender.isEmpty) return _snack('Choose Male or Female.');
    if (_email.text.trim().isEmpty) return _snack('Enter the email address.');
    if (_phone.text.trim().isEmpty) return _snack('Enter the phone number.');
    if (!RegExp(r'^[a-zA-Z0-9_]{3,20}$').hasMatch(_username.text.trim())) {
      return _snack('Username must be 3-20 characters: letters, numbers and underscores only.');
    }
    final pw = _password.text.trim();
    if (_isNew && !RegExp(r'^\d{6}$').hasMatch(pw)) return _snack('The password must be exactly 6 digits.');
    if (!_isNew && pw.isNotEmpty && !RegExp(r'^\d{6}$').hasMatch(pw)) return _snack('The password must be exactly 6 digits.');
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', 'staff/save', body: {
        if (!_isNew) 'id': _s['id'],
        'name': _name.text.trim(),
        'gender': _gender,
        'email': _email.text.trim(),
        'phone': _phone.text.trim(),
        'username': _username.text.trim(),
        if (pw.isNotEmpty) 'password': pw,
        'account_number': _acctNo.text.trim(),
        'bank_name': _bank,
        'account_name': _acctName.text.trim(),
        'employment_date': _emp,
        'role_ids': _roles.toList(),
        if (_classId > 0) 'class_id': _classId,
        if (_sectionId > 0) 'section_id': _sectionId,
      }) as Map);
      if (!mounted) return;
      _dirty = false;
      Navigator.pop(context, d['message']?.toString() ?? 'Saved.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    }
  }

  Future<void> _resolve() async {
    final no = _acctNo.text.trim();
    if (_bank.isEmpty) return _snack('Choose the bank first.');
    if (!RegExp(r'^\d{10}$').hasMatch(no)) return _snack('The account number must be 10 digits.');
    FocusScope.of(context).unfocus();
    setState(() => _resolving = true);
    try {
      final d = Map<String, dynamic>.from(await ref
          .read(appProvider.notifier)
          .authed('POST', 'staff/resolve_account', body: {'account_number': no, 'bank_name': _bank}) as Map);
      if (!mounted) return;
      setState(() {
        _acctName.text = '${d['account_name']}';
        _resolving = false;
      });
      _touch();
      _snack('Account name found.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _resolving = false);
      _snack(e.message);
    }
  }

  Future<void> _idCard() async {
    setState(() => _printing = true);
    final err = await saveStaffIdCards(ref, [(_s['id'] as num).toInt()]);
    if (!mounted) return;
    setState(() => _printing = false);
    if (err != null) _snack(err);
  }

  Future<void> _pick(String kind) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    if (bytes == null) return _snack('That picture could not be read. Try another one.');
    if (bytes.length > 3 * 1024 * 1024) return _snack('The picture is too large. Choose one under 3 MB.');
    setState(() => _busy = true);
    try {
      final d = await ref.read(appProvider.notifier).authedUpload('staff/photo',
          fileField: 'file', bytes: bytes, filename: f.name, fields: {'id': '${_s['id']}', 'kind': kind});
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (kind == 'passport') _photoUrl = (d as Map)['photo_url'] as String?;
        if (kind == 'signature') _sigUrl = (d as Map)['signature_url'] as String?;
        _message = kind == 'passport' ? 'Photo updated.' : 'Signature updated.';
      });
      _snack(_message!);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    }
  }

  Future<bool> _confirm(String title, String text, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _act(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(appProvider.notifier).authed('POST', path, body: {'id': _s['id'], ...body}) as Map);
      if (!mounted) return;
      Navigator.pop(context, d['message']?.toString() ?? 'Done.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    }
  }

  Future<void> _toggleStatus() async {
    final disabling = _s['status'] == 'active';
    final ok = await _confirm(
        disabling ? 'Disable this staff member?' : 'Enable this staff member?',
        disabling ? 'They will not be able to sign in until you enable them again.' : '${_s['name']} will be able to sign in again.',
        disabling ? 'Disable' : 'Enable');
    if (ok) _act('staff/status', {'status': disabling ? 'disabled' : 'active'});
  }

  Future<void> _toggleLock() async {
    final lock = _s['login_restricted'] != true;
    final ok = await _confirm(lock ? 'Lock login?' : 'Unlock login?',
        lock ? '${_s['name']} will be blocked from signing in.' : '${_s['name']} will be able to sign in again.', lock ? 'Lock' : 'Unlock');
    if (ok) _act('staff/status', {'restricted': lock});
  }

  Future<void> _delete() async {
    final ok = await _confirm('Delete permanently?',
        '${_s['name']} will be removed from the system. This cannot be undone.', 'Delete');
    if (ok) _act('staff/delete', {});
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final roles = _maps(widget.options['roles']);
    final classes = _maps(widget.options['classes']);
    final sections = _maps(widget.options['sections']);
    final banks = ((widget.options['banks'] as List?) ?? const []).map((e) => e.toString()).toList();
    final myId = (_s['id'] as num?)?.toInt();
    final isMe = _s['is_me'] == true;
    final bankItems = <String>{...banks, if (_bank.isNotEmpty) _bank}.toList();
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _confirm('Discard changes?', 'You have unsaved changes.', 'Discard');
        if (leave && mounted) {
          setState(() => _dirty = false);
          Navigator.pop(context, _message);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_isNew ? 'Add staff' : 'Edit staff')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (_busy) const LinearProgressIndicator(minHeight: 3),
            if (!_isNew) ...[
              const SizedBox(height: 8),
              Center(
                child: Stack(children: [
                  PersonAvatar(photoUrl: _photoUrl, name: _name.text, radius: 48),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Material(
                      color: cs.primary,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _busy ? null : () => _pick('passport'),
                        child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.photo_camera, size: 18, color: cs.onPrimary)),
                      ),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              if (_sigUrl != null && _sigUrl!.isNotEmpty)
                Center(
                  child: GestureDetector(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (c) => Dialog(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text('Signature', style: Theme.of(c).textTheme.titleMedium),
                            const SizedBox(height: 12),
                            Container(
                              color: Colors.white,
                              padding: const EdgeInsets.all(8),
                              child: Image.network(_sigUrl!, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Padding(padding: EdgeInsets.all(24), child: Text('The signature could not be shown.', style: TextStyle(color: Colors.black54)))),
                            ),
                            const SizedBox(height: 8),
                            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
                          ]),
                        ),
                      ),
                    ),
                    child: Container(
                      width: 180,
                      height: 76,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: cs.outlineVariant)),
                      child: Image.network(_sigUrl!, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Center(child: Text('Preview not available', style: TextStyle(fontSize: 12, color: Colors.black54)))),
                    ),
                  ),
                ),
              if (_sigUrl != null && _sigUrl!.isNotEmpty) const SizedBox(height: 2),
              Center(
                child: TextButton.icon(
                  onPressed: _busy ? null : () => _pick('signature'),
                  icon: const Icon(Icons.draw_outlined),
                  label: Text(_s['has_signature'] == true ? 'Change signature (PNG)' : 'Upload signature (PNG)'),
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('You can add a photo and signature after saving.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ),
            _section('Details'),
            TextField(controller: _name, textCapitalization: TextCapitalization.words, onChanged: (_) => _touch(), decoration: const InputDecoration(labelText: 'Full name')),
            const SizedBox(height: 12),
            PickField<String>(
              value: _gender.isEmpty ? null : _gender,
              decoration: const InputDecoration(labelText: 'Gender'),
              items: const [DropdownMenuItem(value: 'Male', child: Text('Male')), DropdownMenuItem(value: 'Female', child: Text('Female'))],
              onChanged: (v) {
                setState(() => _gender = v ?? '');
                _touch();
              },
            ),
            const SizedBox(height: 12),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, onChanged: (_) => _touch(), decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 12),
            TextField(controller: _phone, keyboardType: TextInputType.phone, onChanged: (_) => _touch(), decoration: const InputDecoration(labelText: 'Phone')),
            const SizedBox(height: 12),
            InkWell(
              onTap: _busy ? null : _pickEmp,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Employment date',
                  helperText: 'Attendance and payroll count from this date. Leave it empty to count every day.',
                  helperMaxLines: 2,
                  suffixIcon: _emp.isEmpty
                      ? const Icon(Icons.calendar_today_outlined)
                      : IconButton(icon: const Icon(Icons.clear), tooltip: 'Clear', onPressed: () { _emp = ''; _touch(); setState(() {}); }),
                ),
                child: Text(_empLabel()),
              ),
            ),
            _section('Sign in'),
            TextField(
              controller: _username,
              autocorrect: false,
              maxLength: 20,
              onChanged: (_) => _touch(),
              decoration: const InputDecoration(labelText: 'Username', helperText: 'Letters, numbers and underscores'),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _password,
              keyboardType: TextInputType.number,
              obscureText: _hidePass,
              maxLength: 6,
              onChanged: (_) => _touch(),
              decoration: InputDecoration(
                labelText: _isNew ? 'Password (6 digits)' : 'New password (6 digits)',
                helperText: _isNew ? null : 'Leave empty to keep the current password',
                suffixIcon: IconButton(
                  icon: Icon(_hidePass ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hidePass = !_hidePass),
                ),
              ),
            ),
            _section('Roles'),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final r in roles)
                FilterChip(
                  avatar: r['allowed'] == true ? null : const Icon(Icons.lock, size: 14),
                  label: Text('${r['name']}'.replaceAll('_', ' ')),
                  selected: _roles.contains((r['id'] as num).toInt()),
                  onSelected: r['allowed'] == true
                      ? (v) {
                          setState(() => v ? _roles.add((r['id'] as num).toInt()) : _roles.remove((r['id'] as num).toInt()));
                          _touch();
                        }
                      : null,
                ),
            ]),
            if (roles.any((r) => r['allowed'] != true))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Locked roles need a higher school plan.', style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ),
            _section('Assignments'),
            PickField<int>(
              value: _classId,
              decoration: const InputDecoration(labelText: 'Class teacher of'),
              items: [
                const DropdownMenuItem(value: 0, child: Text('None')),
                for (final c in classes)
                  DropdownMenuItem(
                    value: (c['id'] as num).toInt(),
                    child: Text('${c['name']}${(c['teacher_id'] != null && (c['teacher_id'] as num).toInt() != myId) ? ' (has a teacher)' : ''}'),
                  ),
              ],
              onChanged: (v) {
                setState(() => _classId = v ?? 0);
                _touch();
              },
            ),
            const SizedBox(height: 12),
            PickField<int>(
              value: _sectionId,
              decoration: const InputDecoration(labelText: 'Head of section'),
              items: [
                const DropdownMenuItem(value: 0, child: Text('None')),
                for (final c in sections) DropdownMenuItem(value: (c['id'] as num).toInt(), child: Text('${c['name']}')),
              ],
              onChanged: (v) {
                setState(() => _sectionId = v ?? 0);
                _touch();
              },
            ),
            _section('Salary account'),
            PickField<String>(
              value: _bank.isEmpty ? '' : _bank,
              decoration: const InputDecoration(labelText: 'Bank'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Not set')),
                for (final b in bankItems) DropdownMenuItem(value: b, child: Text(b)),
              ],
              onChanged: (v) {
                setState(() => _bank = v ?? '');
                _touch();
              },
            ),
            const SizedBox(height: 12),
            TextField(controller: _acctNo, keyboardType: TextInputType.number, maxLength: 20, onChanged: (_) => _touch(), decoration: const InputDecoration(labelText: 'Account number')),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: (_busy || _resolving) ? null : _resolve,
                icon: _resolving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.verified_outlined),
                label: const Text('Verify account name'),
              ),
            ),
            TextField(controller: _acctName, textCapitalization: TextCapitalization.words, onChanged: (_) => _touch(), decoration: const InputDecoration(labelText: 'Account name')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_isNew ? 'Add staff' : 'Save changes'),
            ),
            if (!_isNew && !isMe) ...[
              _section('Account'),
              if (_s['status'] == 'active') ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44)),
                  onPressed: (_busy || _printing) ? null : _idCard,
                  icon: _printing
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.badge_outlined),
                  label: const Text('Make ID card'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44)),
                onPressed: _busy ? null : _toggleLock,
                icon: Icon(_s['login_restricted'] == true ? Icons.lock_open : Icons.lock_outline),
                label: Text(_s['login_restricted'] == true ? 'Unlock login' : 'Lock login'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44)),
                onPressed: _busy ? null : _toggleStatus,
                icon: Icon(_s['status'] == 'active' ? Icons.pause_circle_outline : Icons.play_circle_outline),
                label: Text(_s['status'] == 'active' ? 'Disable staff' : 'Enable staff'),
              ),
              if (_s['status'] != 'active') ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(96, 44), foregroundColor: cs.error),
                  onPressed: _busy ? null : _delete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete permanently'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
