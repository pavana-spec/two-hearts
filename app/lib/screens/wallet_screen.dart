import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/payment_flow.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';
import 'premium_screen.dart';

/// Coin balance and coin packs. Coins pay for voice and video calls.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Wallet? _wallet;
  Perks? _perks;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = context.read<Session>().api;
      final w = await api.wallet();
      Perks? p;
      try {
        p = await api.perks();
      } catch (_) {}
      if (mounted) setState(() => (_wallet = w, _perks = p));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _buy(CoinPack pack) async {
    final session = context.read<Session>();
    setState(() => _busy = true);
    try {
      final r = await session.api.buyCoins(pack.id);
      if (!mounted) return;
      final ok = await completePayment(context, session.api,
          paymentId: r['paymentId'],
          amount: r['amount'],
          payUrl: r['payUrl'],
          devMode: r['devMode'] == true);
      if (ok) {
        await _load();
        await session.refresh();
        if (mounted) showInfo(context, '${pack.coins} coins added');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = _wallet;
    return Scaffold(
      appBar: AppBar(title: const Text('My coins')),
      body: w == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [kRose, kCoral]),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Balance',
                                style: TextStyle(color: Colors.white70)),
                            const SizedBox(height: 4),
                            Row(children: [
                              const Icon(Icons.monetization_on,
                                  color: kCoin, size: 34),
                              const SizedBox(width: 8),
                              Text('${w.balance}',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 36,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(width: 6),
                              const Text('coins',
                                  style: TextStyle(
                                      color: Colors.white70, fontSize: 16)),
                            ]),
                            const SizedBox(height: 10),
                            Text(
                              w.voiceRate == 0 && w.videoRate == 0
                                  ? 'Your calls are free.'
                                  : 'Voice call: ${w.voiceRate} coins · Video call: ${w.videoRate} coins\nOne price per call, talk as long as you like. Free if not answered.',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ]),
                    ),
                    const SizedBox(height: 16),
                    if ((_perks?.firstBuyBonusPercent ?? 0) > 0)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(18)),
                        child: Row(children: [
                          const Text('🎉', style: TextStyle(fontSize: 34)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _perks!.firstBuyBonusPercent >= 100
                                  ? 'First purchase offer: DOUBLE coins on any pack!'
                                  : 'First purchase offer: +${_perks!.firstBuyBonusPercent}% extra coins!',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                            ),
                          ),
                        ]),
                      ),
                    if (_perks != null && !_perks!.premium && _perks!.freeLikesPerDay != null)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.workspace_premium_rounded, color: kGold, size: 32),
                          title: const Text('Get Premium', style: TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: const Text('Unlimited likes, see who liked you, free Top Picks'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => const PremiumScreen()))
                              .then((_) => _load()),
                        ),
                      ),
                    const SizedBox(height: 12),
                    const Text('Buy coins',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: kRose)),
                    const SizedBox(height: 12),
                    for (final p in w.packs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 6),
                            leading: const Icon(Icons.monetization_on,
                                color: kCoin, size: 32),
                            title: Text('${p.coins} coins',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            subtitle: w.voiceRate > 0
                                ? Text(
                                    '≈ ${p.coins ~/ w.voiceRate} min of voice calls')
                                : null,
                            trailing: FilledButton(
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size(96, 42)),
                              onPressed: _busy ? null : () => _buy(p),
                              child: Text('₹${rupees(p.priceInr)}'),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    const Text(
                        'Coins are charged for every started minute of a call. Unused coins stay in your wallet.',
                        style: TextStyle(color: Colors.black54, fontSize: 12)),
                  ],
                ),
              ),
            ),
    );
  }
}
