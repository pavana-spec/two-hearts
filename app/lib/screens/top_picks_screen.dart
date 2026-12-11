import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/coins.dart';
import '../widgets/fx.dart';
import '../widgets/mystery_card.dart';
import 'profile_detail_screen.dart';

/// Today's best vibe matches. Men unlock them for the day with coins (free with Premium).
class TopPicksScreen extends StatefulWidget {
  const TopPicksScreen({super.key});

  @override
  State<TopPicksScreen> createState() => _TopPicksScreenState();
}

class _TopPicksScreenState extends State<TopPicksScreen> {
  ({bool ready, bool unlocked, int price, List<TopPick> picks})? _data;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await context.read<Session>().api.topPicks();
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _unlock() async {
    final d = _data!;
    final ok = await confirmCoins(context,
        coins: d.price, title: "Unlock today's Top Picks?", body: '${d.price} coins to see all ${d.picks.length} of today\'s best matches for you.');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final s = context.read<Session>();
    try {
      await s.api.unlockTopPicks();
      await s.refresh();
      await _load();
    } catch (e) {
      if (mounted) await handlePaidError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const DecoratedBox(decoration: BoxDecoration(gradient: kRomanceGradient)),
        title: const Text("Today's Top Picks"),
      ),
      body: d == null
          ? const Center(child: PulsingHeart(size: 44))
          : !d.ready
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Add your interests and vibe to your profile to get Top Picks.', textAlign: TextAlign.center),
                  ),
                )
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(gradient: kRomanceGradient, borderRadius: BorderRadius.circular(20)),
                    child: const Row(children: [
                      Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 32),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text("Your best vibe matches today, picked from everyone's interests and answers. New picks every morning.",
                            style: TextStyle(color: Colors.white)),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  if (d.picks.isEmpty)
                    const Padding(padding: EdgeInsets.all(24), child: Text('No picks today. Check back tomorrow!', textAlign: TextAlign.center)),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.72,
                    children: [
                      for (final t in d.picks)
                        d.unlocked && t.profile != null
                            ? _open(t)
                            : MysteryCard(
                                initial: t.initial,
                                subtitle: '${t.percent}% vibe · ${t.city ?? ''}',
                                action: 'Unlock · ${d.price} coins',
                                onTap: () => _busy ? null : _unlock(),
                              ),
                    ],
                  ),
                  if (!d.unlocked && d.picks.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _busy ? null : _unlock,
                      icon: const Icon(Icons.lock_open_rounded),
                      label: Text('Unlock all ${d.picks.length} · ${d.price} coins'),
                    ),
                  ],
                ]),
    );
  }

  Widget _open(TopPick t) {
    final p = t.profile!;
    return GestureDetector(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ProfileDetailScreen(userId: p.userId, preview: p)))
          .then((_) => _load()),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(fit: StackFit.expand, children: [
          if (p.photoUrl != null)
            Image.network(p.photoUrl!, fit: BoxFit.cover)
          else
            DecoratedBox(
              decoration: const BoxDecoration(gradient: kRomanceGradient),
              child: Center(
                child: Text(p.fullName[0], style: const TextStyle(fontSize: 64, color: Colors.white, fontWeight: FontWeight.w900)),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0.5, 1],
                  colors: [Colors.transparent, Color(0xCC2A0A14)]),
            ),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
              child: Text('${t.percent}% vibe', style: const TextStyle(color: kRose, fontWeight: FontWeight.bold, fontSize: 12)),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p.fullName.split(' ').first}, ${p.age}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
              Text(p.occupation, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
        ]),
      ),
    );
  }
}
