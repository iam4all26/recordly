import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state.dart';
import 'campus_widgets.dart';
import 'rk_kit.dart';
import 'widgets.dart';

/// Library: the catalogue with stock, and the books out on loan (website: library/books.php and library/loans.php). Admin or librarian.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  List<Map<String, dynamic>> _books = [], _loans = [], _available = [];
  final _search = TextEditingController();
  int _tab = 0;
  bool _loading = true, _busy = false;
  String? _error;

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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final b = Map<String, dynamic>.from(await _ctrl.authed('GET', 'library/books', query: {if (_search.text.trim().isNotEmpty) 'q': _search.text.trim()}) as Map);
      final l = Map<String, dynamic>.from(await _ctrl.authed('GET', 'library/loans') as Map);
      _books = campusList(b['books']);
      _loans = campusList(l['loans']);
      _available = campusList(l['available_books']);
    } catch (e) {
      _error = campusMsg(e, 'Could not load the library.');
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

  Future<void> _editBook([Map<String, dynamic>? book]) async {
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BookSheet(book: book),
    );
    if (r != null) await _post('library/books/save', r);
  }

  Future<void> _deleteBook(Map<String, dynamic> b) async {
    final ok = await rkConfirm(context,
        title: 'Remove this book?',
        text: '"${b['title']}" is removed from the catalogue. A book with copies out on loan cannot be removed.',
        action: 'Remove',
        icon: Icons.delete_outline,
        danger: true);
    if (ok) await _post('library/books/delete', {'id': b['id']});
  }

  Future<void> _lend() async {
    final r = await showAppSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LendSheet(books: _available),
    );
    if (r != null) await _post('library/issue', r, fallback: 'Could not lend the book.');
  }

  Future<void> _takeBack(Map<String, dynamic> l) async {
    final ok = await rkConfirm(context,
        title: 'Take this book back?',
        text: '${l['student']} returns "${l['book']}". The copy goes back on the shelf.',
        action: 'Take back',
        icon: Icons.assignment_return_outlined);
    if (ok) await _post('library/return', {'id': l['id']}, fallback: 'Could not take the book back.');
  }

  Widget _bookCard(Map<String, dynamic> b) {
    final cs = Theme.of(context).colorScheme;
    final avail = (b['available'] as num).toInt();
    final total = (b['total'] as num).toInt();
    final info = [if ('${b['author']}'.isNotEmpty) '${b['author']}', if ('${b['isbn']}'.isNotEmpty) 'ISBN ${b['isbn']}', if ('${b['shelf']}'.isNotEmpty) 'Shelf ${b['shelf']}'];
    return RkCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RkTile(Icons.menu_book_outlined, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${b['title']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
              if (info.isNotEmpty) Text(info.join('  |  '), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 8),
          Padding(padding: const EdgeInsets.only(right: 8), child: RkPill('$avail of $total in', avail > 0 ? Colors.green.shade700 : Colors.red.shade700)),
        ]),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton.icon(onPressed: _busy ? null : () => _editBook(b), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit')),
          IconButton(tooltip: 'Remove', icon: Icon(Icons.delete_outline, color: Colors.red.shade700), onPressed: _busy ? null : () => _deleteBook(b)),
        ]),
      ]),
    );
  }

  Widget _catalogueTab() {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
      TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _load(),
        decoration: InputDecoration(labelText: 'Search title, author or ISBN', prefixIcon: const Icon(Icons.search), suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _load)),
      ),
      const SizedBox(height: 12),
      SizedBox(width: double.infinity, height: 50, child: FilledButton.icon(onPressed: _busy ? null : () => _editBook(), icon: const Icon(Icons.add), label: const Text('Add book'))),
      const SizedBox(height: 14),
      if (_books.isEmpty) const RkEmpty('No books found.', icon: Icons.menu_book_outlined) else ..._books.map(_bookCard),
    ]);
  }

  Widget _loanCard(Map<String, dynamic> l) {
    final cs = Theme.of(context).colorScheme;
    final over = (l['overdue_days'] as num).toInt();
    return RkCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${l['book']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
          if (over > 0) RkPill('$over ${over == 1 ? 'day' : 'days'} overdue', Colors.red.shade700) else RkPill('On time', Colors.green.shade700),
        ]),
        const SizedBox(height: 4),
        Text([ '${l['student']}', if ('${l['reg_number']}'.isNotEmpty) '${l['reg_number']}'].join('  |  '), style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text('Borrowed ${campusDate(l['borrowed_date'])}  |  Due ${campusDate(l['due_date'])}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(onPressed: _busy ? null : () => _takeBack(l), icon: const Icon(Icons.assignment_return_outlined, size: 18), label: const Text('Take back')),
        ),
      ]),
    );
  }

  Widget _loansTab() {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 28), children: [
      SizedBox(
        width: double.infinity,
        height: 50,
        child: FilledButton.icon(onPressed: _busy || _available.isEmpty ? null : _lend, icon: const Icon(Icons.outbox_outlined), label: const Text('Lend a book')),
      ),
      if (_available.isEmpty && _books.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text('Every book is out on loan right now.', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant))),
      const SizedBox(height: 14),
      if (_loans.isEmpty) const RkEmpty('No book is out on loan.', icon: Icons.assignment_turned_in_outlined) else ..._loans.map(_loanCard),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(children: [
        RkHeader('Library',
            subtitle: _loading ? 'Books and loans' : '${_books.length} ${_books.length == 1 ? 'title' : 'titles'}  |  ${_loans.length} out on loan',
            trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.local_library_outlined, size: 44, color: Colors.white.withValues(alpha: 0.30)),
            )),
        RkPillTabs(labels: const ['Catalogue', 'On loan'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(16), child: ErrorBox(_error!))
                  : RefreshIndicator(onRefresh: _load, child: _tab == 0 ? _catalogueTab() : _loansTab()),
        ),
      ]),
    );
  }
}

Widget _sheetPad(BuildContext ctx, List<Widget> children) => Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
    );

class _BookSheet extends StatefulWidget {
  final Map<String, dynamic>? book;
  const _BookSheet({this.book});

  @override
  State<_BookSheet> createState() => _BookSheetState();
}

class _BookSheetState extends State<_BookSheet> {
  late final _title = TextEditingController(text: '${widget.book?['title'] ?? ''}');
  late final _author = TextEditingController(text: '${widget.book?['author'] ?? ''}');
  late final _isbn = TextEditingController(text: '${widget.book?['isbn'] ?? ''}');
  late final _shelf = TextEditingController(text: '${widget.book?['shelf'] ?? ''}');
  late final _copies = TextEditingController(text: '${widget.book?['total'] ?? 1}');
  String? _error;

  void _save() {
    final copies = int.tryParse(_copies.text.trim()) ?? 0;
    if (_title.text.trim().isEmpty) return setState(() => _error = 'Type the book title.');
    if (copies < 1) return setState(() => _error = 'Copies must be at least 1.');
    Navigator.pop(context, {
      if (widget.book != null) 'id': widget.book!['id'],
      'title': _title.text.trim(),
      'author': _author.text.trim(),
      'isbn': _isbn.text.trim(),
      'shelf': _shelf.text.trim(),
      'copies': copies,
    });
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.book != null;
    return _sheetPad(context, [
      RkSheetTop(Icons.menu_book_outlined, edit ? 'Edit book' : 'Add book', subtitle: edit ? 'Stock follows the change in copies' : 'New title for the catalogue'),
      const SizedBox(height: 14),
      TextField(controller: _title, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Title')),
      const SizedBox(height: 12),
      TextField(controller: _author, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Author (optional)')),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(controller: _isbn, decoration: const InputDecoration(labelText: 'ISBN (optional)'))),
        const SizedBox(width: 12),
        Expanded(child: TextField(controller: _shelf, decoration: const InputDecoration(labelText: 'Shelf (optional)'))),
      ]),
      const SizedBox(height: 12),
      TextField(controller: _copies, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total copies')),
      if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
      const SizedBox(height: 16),
      RkButton(edit ? 'Save changes' : 'Add book', icon: Icons.check, onPressed: _save),
    ]);
  }
}

class _LendSheet extends StatefulWidget {
  final List<Map<String, dynamic>> books;
  const _LendSheet({required this.books});

  @override
  State<_LendSheet> createState() => _LendSheetState();
}

class _LendSheetState extends State<_LendSheet> {
  Map<String, dynamic>? _student;
  int? _book;
  DateTime _due = DateTime.now().add(const Duration(days: 14));
  String? _error;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, helpText: 'Due back on', initialDate: _due, firstDate: now, lastDate: DateTime(now.year + 2));
    if (d != null) setState(() => _due = d);
  }

  void _save() {
    if (_student == null) return setState(() => _error = 'Choose a student.');
    if (_book == null) return setState(() => _error = 'Choose a book.');
    Navigator.pop(context, {'student_id': _student!['id'], 'book_id': _book, 'due_date': campusIso(_due)});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _sheetPad(context, [
      const RkSheetTop(Icons.outbox_outlined, 'Lend a book', subtitle: 'Give a book to a student'),
      const SizedBox(height: 14),
      CampusStudentPicker(path: 'library/students', selected: _student, onChanged: (s) => setState(() => _student = s)),
      const SizedBox(height: 12),
      PickField<int>(
        value: _book,
        decoration: const InputDecoration(labelText: 'Book'),
        items: [for (final b in widget.books) DropdownMenuItem<int>(value: (b['id'] as num).toInt(), child: Text('${b['title']}  (${b['available']} in)', overflow: TextOverflow.ellipsis))],
        onChanged: (v) => setState(() => _book = v),
      ),
      const SizedBox(height: 12),
      InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _pickDate,
        child: InputDecorator(
          decoration: InputDecoration(labelText: 'Due back on', suffixIcon: Icon(Icons.calendar_today_outlined, size: 20, color: cs.primary)),
          child: Text(campusDate(campusIso(_due)), style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
      if (_error != null) ...[const SizedBox(height: 10), ErrorBox(_error!)],
      const SizedBox(height: 16),
      RkButton('Lend book', icon: Icons.check, onPressed: _save),
    ]);
  }
}
