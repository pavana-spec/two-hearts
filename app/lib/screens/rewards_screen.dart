import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';

/// Women: reward points earned from gifts, and cash-out to UPI.
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  Rewards? _r;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<Session>().api.rewards();
      if (mounted) setState(() => _r = r);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _cashOut() async {
    final r = _r!;
    final upi = TextEditingController();
    final pts = TextEditingController(text: '${r.points}');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Cash out to UPI', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('1 point = ₹${r.rupeesPerPoint}. Minimum ${r.minPoints} points. Paid to your UPI within 3 working days.',
              style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 14),
          TextField(
            controller: pts,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Points', prefixIcon: Icon(Icons.stars_rounded, color: kGold)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: upi,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'UPI ID', hintText: 'name@okaxis', prefixIcon: Icon(Icons.account_balance_wallet_rounded)),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Request cash-out')),
        ]),
      ),
    );
    if (ok != true || !mounted) return;
    final p = int.tryParse(pts.text.trim()) ?? 0;
    setState(() => _busy = true);
    try {
      await context.read<Session>().api.cashOut(p, upi.text.trim());
      await context.read<Session>().refresh();
      await _load();
      if (mounted) showInfo(context, 'Cash-out requested 💸');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const DecoratedBox(decoration: BoxDecoration(gradient: kGoldGradient)),
        title: const Text('My rewards'),
      ),
      body: r == null
          ? const Center(child: PulsingHeart(size: 44))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(20), children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(26),
                      boxShadow: const [BoxShadow(color: Color(0x44F5B301), blurRadius: 18, offset: Offset(0, 8))]),
                  child: Column(children: [
                    const Text('Reward points', style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 4),
                    Text('${r.points}', style: const TextStyle(color: Colors.white, fontSize: 48, fontWeight: FontWeight.w900)),
                    Text('≈ ₹${(r.points * r.rupeesPerPoint).toStringAsFixed(0)}',
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFFE08E00)),
                      onPressed: _busy || r.points < r.minPoints ? null : _cashOut,
                      icon: const Icon(Icons.account_balance_wallet_rounded),
                      label: Text(r.points < r.minPoints ? 'Cash out from ${r.minPoints} points' : 'Cash out to UPI'),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                Text('You earn ${r.sharePercent}% of every gift you receive as points. 🌹 🍫 🧸 💍',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
                if (r.payouts.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const Text('Cash-outs', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  for (final p in r.payouts)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        p['status'] == 'PAID' ? Icons.check_circle_rounded : (p['status'] == 'REJECTED' ? Icons.cancel_rounded : Icons.schedule_rounded),
                        color: p['status'] == 'PAID' ? Colors.green : (p['status'] == 'REJECTED' ? Colors.redAccent : kGold),
                      ),
                      title: Text('₹${p['amountInr']} to ${p['upiId']}'),
                      subtitle: Text('${p['status'] == 'REQUESTED' ? 'Processing' : p['status'] == 'PAID' ? 'Paid' : 'Not paid, points returned'}'
                          '${p['note'] != null ? ' · ${p['note']}' : ''}'),
                      trailing: Text(DateFormat('d MMM').format(DateTime.parse(p['createdAt']).toLocal()),
                          style: const TextStyle(color: Colors.black45)),
                    ),
                ],
                const SizedBox(height: 20),
                const Text('Gifts you received', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                if (r.earned.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('No gifts yet. Matches can send you roses, chocolates and more in chat.', style: TextStyle(color: Colors.black54)),
                  ),
                for (final g in r.earned)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Text((g['text'] as String).split(' ').first, style: const TextStyle(fontSize: 30)),
                    title: Text('${(g['text'] as String).split(' ').skip(1).join(' ')} from ${g['from']}'),
                    subtitle: Text(DateFormat('d MMM, h:mm a').format(DateTime.parse(g['createdAt']).toLocal())),
                    trailing: Text('+${g['points']}', style: const TextStyle(color: Color(0xFFE08E00), fontWeight: FontWeight.w900, fontSize: 16)),
                  ),
              ]),
            ),
    );
  }
}
