import 'package:flutter/material.dart';

import '../screens/premium_screen.dart';
import '../screens/wallet_screen.dart';
import '../services/api.dart';
import '../theme.dart';

/// "Use 15 coins?" confirmation. Returns true when the member agrees (or the price is 0).
Future<bool> confirmCoins(BuildContext context, {required int coins, required String title, required String body}) async {
  if (coins <= 0) return true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton.icon(
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.monetization_on, color: kCoin, size: 18),
          label: Text('Use $coins coins'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Shows the error and, for "not enough coins" (402), opens My coins; for
/// "out of likes" (429 on likes), offers Premium.
Future<void> handlePaidError(BuildContext context, Object e) async {
  showError(context, e);
  if (e is ApiException && e.status == 402) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen()));
  } else if (e is ApiException && e.status == 429 && e.message.contains('Premium')) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PremiumScreen()));
  }
}
