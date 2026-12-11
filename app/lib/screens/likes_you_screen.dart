import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/coins.dart';
import '../widgets/fx.dart';
import '../widgets/mystery_card.dart';
import 'match_screen.dart';
import 'premium_screen.dart';
import 'profile_detail_screen.dart';

/// People who liked me. Men see them hidden until they reveal one (coins) or get Premium.
class LikesYouScreen extends StatefulWidget {
  const LikesYouScreen({super.key});

  @override
  State<LikesYouScreen> createState() => _LikesYouScreenState();
}

class _LikesYouScreenState extends State<LikesYouScreen> {
  List<LikeItem>? _likes;
  int _price = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<Session>().api.likes();
      if (mounted) setState(() => (_likes = r.likes, _price = r.price));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _reveal(LikeItem l) async {
    final ok = await confirmCoins(context,
        coins: _price,
        title: 'See who liked you?',
        body: '$_price coins to reveal this ${l.superLike ? 'Super Like' : 'like'}. If you like them back, it\'s a match!');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final s = context.read<Session>();
    try {
      await s.api.revealLike(l.interestId);
      await s.refresh();
      await _load();
    } catch (e) {
      if (mounted) await handlePaidError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _likeBack(Profile p) async {
    setState(() => _busy = true);
    try {
      final r = await context.read<Session>().api.sendInterest(p.userId);
      if (!mounted) return;
      if (r.matched) await MatchScreen.show(context, r.profile ?? p);
      await _load();
    } catch (e) {
      if (mounted) await handlePaidError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final likes = _likes;
    final locked = likes?.where((l) => !l.revealed).length ?? 0;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const DecoratedBox(decoration: BoxDecoration(gradient: kRomanceGradient)),
        title: Text(likes == null ? 'Likes you' : '${likes.length} ${likes.length == 1 ? 'person likes' : 'people like'} you'),
      ),
      body: likes == null
          ? const Center(child: PulsingHeart(size: 44))
          : likes.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      PulsingHeart(size: 56),
                      SizedBox(height: 14),
                      Text('No new likes yet', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      SizedBox(height: 6),
                      Text('Add more photos and confirm your work email to get noticed.',
                          textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                    ]),
                  ),
                )
              : ListView(padding: const EdgeInsets.all(16), children: [
                  if (locked > 0 && _price > 0)
                    GestureDetector(
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => const PremiumScreen()))
                          .then((_) => _load()),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(20)),
                        child: Row(children: [
                          const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 36),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text('See all $locked ${locked == 1 ? 'like' : 'likes'} free with Premium',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: Colors.white),
                        ]),
                      ),
                    ),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.72,
                    children: [for (final l in likes) _tile(l)],
                  ),
                  if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: PulsingHeart(size: 32))),
                ]),
    );
  }

  Widget _tile(LikeItem l) {
    if (!l.revealed) {
      return MysteryCard(
        initial: l.initial,
        subtitle: [if (l.age != null) '${l.age}', if (l.city != null) l.city!].join(' · '),
        badge: l.superLike ? const SuperLikeBadge() : null,
        action: 'See who · $_price coins',
        onTap: () => _busy ? null : _reveal(l),
      );
    }
    final p = l.profile!;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProfileDetailScreen(userId: p.userId, preview: p))),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(fit: StackFit.expand, children: [
          if (p.photoUrl != null)
            Image.network(p.photoUrl!, fit: BoxFit.cover)
          else
            DecoratedBox(
              decoration: const BoxDecoration(gradient: kRomanceGradient),
              child: Center(child: Avatar(url: null, name: p.fullName, radius: 44)),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0.5, 1],
                  colors: [Colors.transparent, Color(0xCC2A0A14)]),
            ),
          ),
          if (l.superLike) const Positioned(top: 10, left: 10, child: SuperLikeBadge()),
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${p.fullName.split(' ').first}, ${p.age}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
              Text(p.city, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 6),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(36), padding: EdgeInsets.zero),
                onPressed: _busy ? null : () => _likeBack(p),
                icon: const Icon(Icons.favorite_rounded, size: 16),
                label: const Text('Like back', style: TextStyle(fontSize: 13)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
