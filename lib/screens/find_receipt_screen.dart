import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'receipt_screen.dart';

/// Type a receipt number; if it exists the receipt opens (with its Save PDF button, in the school's receipt design).
class FindReceiptScreen extends ConsumerStatefulWidget {
  const FindReceiptScreen({super.key});

  @override
  ConsumerState<FindReceiptScreen> createState() => _FindReceiptScreenState();
}

class _FindReceiptScreenState extends ConsumerState<FindReceiptScreen> {
  final _num = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _num.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final n = int.tryParse(_num.text.trim()) ?? 0;
    if (n <= 0) {
      setState(() => _error = 'Type the receipt number, digits only.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(appProvider.notifier).authed('GET', 'fees/receipt', query: {'number': n});
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(number: n)));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not reach the server. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Find receipt')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Type a receipt number to see it and save it as a PDF.', style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          TextField(
            controller: _num,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _busy ? null : _find(),
            decoration: const InputDecoration(labelText: 'Receipt number', prefixIcon: Icon(Icons.receipt_long_outlined)),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: cs.error)),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _busy ? null : _find,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.search),
            label: const Text('Find receipt'),
          ),
        ],
      ),
    );
  }
}
