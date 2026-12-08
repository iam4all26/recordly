import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Shows a payment page (Paystack) inside the app. Pops true when the payment page sends the user back to the school's
/// callback address (the payment finished or was cancelled there), and false when the user closes the screen.
class PaymentWebViewScreen extends StatefulWidget {
  final String url;
  final String title;
  /// Any address containing this text is treated as "the payment is over".
  final String doneMarker;
  const PaymentWebViewScreen({super.key, required this.url, this.title = 'Payment', this.doneMarker = 'buy_sms_units.php'});

  @override
  State<PaymentWebViewScreen> createState() => _PaymentWebViewScreenState();
}

class _PaymentWebViewScreenState extends State<PaymentWebViewScreen> {
  late final WebViewController _c;
  int _progress = 0;
  bool _done = false;

  void _finish(bool v) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(v);
  }

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onNavigationRequest: (r) {
          if (r.url.contains(widget.doneMarker)) {
            _finish(true);
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  Future<bool> _confirmClose() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave payment?'),
        content: const Text('If you already paid, we will check the payment when you go back. If not, nothing is charged.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Stay')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Leave')),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _c.canGoBack()) {
          await _c.goBack();
          return;
        }
        if (await _confirmClose()) _finish(false);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () async {
              if (await _confirmClose()) _finish(false);
            },
          ),
          bottom: _progress < 100 ? PreferredSize(preferredSize: const Size.fromHeight(3), child: LinearProgressIndicator(value: _progress / 100)) : null,
        ),
        body: SafeArea(child: WebViewWidget(controller: _c)),
      ),
    );
  }
}
