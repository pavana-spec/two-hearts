import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/coins.dart';
import '../widgets/fx.dart';

/// Premium membership bought with coins: unlimited likes and free perks.
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});

  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  Perks? _perks;
  String _plan = 'month';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await context.read<Session>().api.perks();
      if (mounted) setState(() => _perks = p);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _buy() async {
    final perks = _perks!;
    final plan = perks.plans.firstWhere((p) => p.id == _plan);
    final ok = await confirmCoins(context,
        coins: plan.coins,
        title: 'Get Premium for ${plan.days} days?',
        body: '${plan.coins} coins will be used. Premium starts right away${perks.premium ? ' and is added to your current Premium' : ''}.');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final s = context.read<Session>();
    try {
      await s.api.buyPremium(plan.id);
      await s.refresh();
      await _load();
      if (mounted) {
        showInfo(context, 'Welcome to Premium 👑');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) await handlePaidError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _perks;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, foregroundColor: Colors.white),
      body: p == null
          ? const Center(child: PulsingHeart(size: 44))
          : ListView(padding: EdgeInsets.zero, children: [
              Container(
                padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 56, 24, 32),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF3A0A1E), Color(0xFF8E1238), Color(0xFFD6305C)],
                  ),
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
                ),
                child: Column(children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: const BoxDecoration(gradient: kGoldGradient, shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: Color(0x66F5B301), blurRadius: 30)]),
                    child: const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 48),
                  ),
                  const SizedBox(height: 14),
                  const Text('Two Hearts Premium',
                      style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Text(
                    p.premium && p.premiumUntil != null
                        ? 'Active until ${DateFormat('d MMM yyyy').format(p.premiumUntil!)}'
                        : 'Find your match faster',
                    style: const TextStyle(color: Color(0xFFFFD86B), fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _perk(Icons.all_inclusive_rounded, 'Unlimited likes',
                      p.freeLikesPerDay == null ? 'Like as many people as you want' : 'No more ${p.freeLikesPerDay}-a-day limit'),
                  _perk(Icons.visibility_rounded, 'See who liked you', 'Every like, revealed for free'),
                  _perk(Icons.star_rounded, '1 free Super Like every day', 'Stand out at the top of her Discover'),
                  _perk(Icons.auto_awesome_rounded, 'Daily Top Picks free', "Today's 5 best vibe matches"),
                  _perk(Icons.replay_rounded, 'Free rewinds', 'Undo a left swipe anytime'),
                  _perk(Icons.workspace_premium_rounded, 'Premium badge', 'Show you are serious'),
                  const SizedBox(height: 18),
                  Row(children: [
                    for (final plan in p.plans) ...[
                      Expanded(child: _planCard(plan)),
                      if (plan != p.plans.last) const SizedBox(width: 12),
                    ],
                  ]),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 56,
                    child: DecoratedBox(
                      decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(16),
                          boxShadow: const [BoxShadow(color: Color(0x55F5B301), blurRadius: 14, offset: Offset(0, 6))]),
                      child: TextButton(
                        onPressed: _busy ? null : _buy,
                        style: TextButton.styleFrom(foregroundColor: Colors.white),
                        child: Text(
                            _busy ? 'Please wait…' : (p.premium ? 'Extend Premium' : 'Get Premium'),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('You have ${p.balance} coins', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
                ]),
              ),
            ]),
    );
  }

  Widget _perk(IconData icon, String title, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: kGold.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: const Color(0xFFE08E00), size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              Text(text, style: const TextStyle(color: Colors.black54, fontSize: 13)),
            ]),
          ),
        ]),
      );

  Widget _planCard(PremiumPlan plan) {
    final selected = plan.id == _plan;
    final perDay = (plan.coins / plan.days).toStringAsFixed(0);
    return GestureDetector(
      onTap: () => setState(() => _plan = plan.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? kGold.withValues(alpha: 0.12) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? kGold : Colors.black12, width: selected ? 2.5 : 1),
        ),
        child: Column(children: [
          if (plan.days >= 30)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: kRose, borderRadius: BorderRadius.circular(8)),
              child: const Text('BEST VALUE', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
            ),
          Text(plan.days >= 30 ? '1 month' : '${plan.days} days', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.monetization_on, color: kCoin, size: 20),
            const SizedBox(width: 4),
            Text('${plan.coins}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          ]),
          Text('≈ $perDay coins/day', style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
      ),
    );
  }
}
