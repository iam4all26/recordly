import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/state.dart';
import 'payment_webview_screen.dart';

/// Starts an online payment on the server, shows the gateway's page inside the app, then asks the server whether it went through.
/// Returns the server's answer (done, kind, receipt_number or pin, message) or null when nothing was paid. Used for school fees and result PINs.
Future<Map<String, dynamic>?> parentPayOnline(
  BuildContext context,
  AppController ctrl, {
  required String startPath,
  required Map<String, dynamic> body,
  required String title,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String s) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));
  try {
    final r = await ctrl.authed('POST', startPath, body: body) as Map;
    final ref = '${r['reference']}';
    if (!context.mounted) return null;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PaymentWebViewScreen(url: '${r['payment_url']}', title: title, doneMarker: 'rk_pay_done')),
    );
    // whatever the user did on the payment page, the server decides by asking the gateway
    final v = await ctrl.authed('POST', 'parent/pay/verify', body: {'reference': ref}) as Map;
    return Map<String, dynamic>.from(v);
  } on ApiException catch (e) {
    say(e.message);
  } catch (_) {
    say('Could not complete the payment check. Check your connection, then open this page again.');
  }
  return null;
}
