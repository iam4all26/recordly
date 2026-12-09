import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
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

class _PaymentWebViewScreenState extends State<PaymentWebViewScreen> with WidgetsBindingObserver {
  late final WebViewController _c;
  int _progress = 0;
  bool _done = false;
  bool _wentExternal = false; // the user was sent to a bank app (OPay and others) to finish paying
  bool _backFromBank = false;

  static bool _isWeb(String u) {
    final l = u.toLowerCase();
    return l.startsWith('http://') || l.startsWith('https://') || l.startsWith('about:') || l.startsWith('data:') || l.startsWith('blob:') || l.startsWith('javascript:');
  }

  /// Addresses to try, in order, for a link that is not a web page (opay://, intent://, a wrapper such as btravel://...?action=opay://...).
  static List<Uri> _appLinks(String url) {
    final out = <String>[];
    if (url.toLowerCase().startsWith('intent://')) {
      final m = RegExp(r'scheme=([a-zA-Z][a-zA-Z0-9+.\-]*);').firstMatch(url);
      final hash = url.indexOf('#Intent');
      if (m != null) out.add('${m.group(1)}://${url.substring('intent://'.length, hash > 0 ? hash : url.length)}');
      final fb = RegExp(r'S\.browser_fallback_url=([^;]+)').firstMatch(url);
      if (fb != null) out.add(Uri.decodeComponent(fb.group(1)!));
    } else {
      out.add(url);
      final u = Uri.tryParse(url);
      final inner = u?.queryParameters['action'];
      if (inner != null && inner.contains('://')) out.add(inner);
    }
    return [for (final o in out) if (Uri.tryParse(o) != null) Uri.parse(o)];
  }

  Future<void> _openBankApp(String url) async {
    for (final u in _appLinks(url)) {
      try {
        if (_isWeb(u.toString())) {
          await _c.loadRequest(u);
          return;
        }
        if (await launchUrl(u, mode: LaunchMode.externalApplication)) {
          _wentExternal = true;
          return;
        }
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('That bank app could not be opened. Is it installed? You can choose another way to pay on the page.')));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _wentExternal && mounted) {
      _wentExternal = false;
      setState(() => _backFromBank = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _finish(bool v) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(v);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
          if (!_isWeb(r.url)) {
            _openBankApp(r.url);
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
        body: SafeArea(
          child: Column(children: [
            if (_backFromBank)
              Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(children: [
                    const Expanded(child: Text('Back from your bank app? If you have paid, check the payment now.')),
                    TextButton(
                      style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
                      onPressed: () => setState(() => _backFromBank = false),
                      child: const Text('Not yet'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                      onPressed: () => _finish(true),
                      child: const Text('Check payment'),
                    ),
                  ]),
                ),
              ),
            Expanded(child: WebViewWidget(controller: _c)),
          ]),
        ),
      ),
    );
  }
}
