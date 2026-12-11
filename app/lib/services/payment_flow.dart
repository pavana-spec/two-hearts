import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import 'api.dart';

String rupees(num v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

Future<bool?> confirmDialog(
        BuildContext context, String title, String text, String action) =>
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );

/// Completes a payment the backend started: a test button in test mode,
/// otherwise Razorpay's page in the browser and an "I've paid" check.
/// Returns true when the payment went through.
Future<bool> completePayment(
  BuildContext context,
  Api api, {
  required String paymentId,
  required num amount,
  String? payUrl,
  bool devMode = false,
}) async {
  final amountText = rupees(amount);
  if (devMode) {
    final ok = await confirmDialog(context, 'Test payment',
        'Test mode: pretend to pay ₹$amountText?', 'Pay ₹$amountText');
    if (ok != true) return false;
    await api.devCompletePayment(paymentId);
    return true;
  }
  await launchUrl(Uri.parse(payUrl!), mode: LaunchMode.externalApplication);
  if (!context.mounted) return false;
  while (context.mounted) {
    if (!context.mounted) return false;
    final paid = await confirmDialog(
        context,
        'Complete your payment',
        'Pay ₹$amountText on the Razorpay page that opened, then come back and tap "I\'ve paid".',
        "I've paid");
    if (paid != true) return false;
    final status = await api.paymentStatus(paymentId);
    if (status == 'PAID') return true;
    if (!context.mounted) return false;
    if (status == 'EXPIRED' || status == 'FAILED') {
      showError(context, 'Payment was not completed. Please try again.');
      return false;
    }
    showError(context,
        'Payment not received yet. Please wait a moment and try again.');
  }
  return false;
}
