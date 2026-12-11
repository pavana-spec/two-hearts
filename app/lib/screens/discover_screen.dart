import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';
import '../widgets/coins.dart';
import '../widgets/mystery_card.dart';
import '../widgets/smart_photo.dart';
import 'likes_you_screen.dart';
import 'match_screen.dart';
import 'premium_screen.dart';
import 'top_picks_screen.dart';
import 'profile_detail_screen.dart';
import 'profile_form_screen.dart';
import '../services/payment_flow.dart';

/// Swipe deck: right (or ♥) sends a like, left (or ✕) skips.
/// When the like is mutual the "It's a match!" screen opens.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen>
    with SingleTickerProviderStateMixin {
  static const _skippedKey = 'discover_skipped_v1';

  final List<Profile> _deck = [];
  final Set<String> _skipped = {};
  bool _loading = true;
  String? _error;
  int _page = 1;
  bool _noMore = false;

  Offset _drag = Offset.zero;
  late final AnimationController _fly = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 320));
  Offset _flyFrom = Offset.zero, _flyTo = Offset.zero;
  bool _busy = false;
  int _photo = 0; // which photo of the top card is showing
  Perks? _perks; // likes left, prices, Premium
  Profile? _lastSkipped; // for Rewind
  bool _verifiedOnly = false; // show only selfie-verified members
  bool _myTypeOnly = false; // show only people who fit my ideal-partner choices

  @override
  void initState() {
    super.initState();
    _fly.addListener(() => setState(() => _drag =
        Offset.lerp(_flyFrom, _flyTo, Curves.easeIn.transform(_fly.value))!));
    _init();
  }

  @override
  void dispose() {
    _fly.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _skipped.addAll(prefs.getStringList(_skippedKey) ?? const []);
    _loadPerks();
    await _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _page = 1;
      _noMore = false;
      _deck.clear();
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Keep fetching pages until there are cards to show (skipped people are left out).
      while (!_noMore && _deck.length < 3) {
        final r = await context.read<Session>().api.discover(page: _page, verifiedOnly: _verifiedOnly, myType: _myTypeOnly);
        _page++;
        if (r.results.isEmpty) _noMore = true;
        _deck.addAll(r.results.where((p) =>
            !_skipped.contains(p.userId) &&
            !_deck.any((d) => d.userId == p.userId)));
        if (r.results.length < 20) _noMore = true;
      }
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _startOver() async {
    _skipped.clear();
    (await SharedPreferences.getInstance()).remove(_skippedKey);
    await _load(reset: true);
  }

  // ----- swiping -----

  void _onPanUpdate(DragUpdateDetails d) {
    if (_busy) return;
    setState(() => _drag += d.delta);
  }

  void _onPanEnd(DragEndDetails d) {
    if (_busy) return;
    final w = MediaQuery.of(context).size.width;
    final vx = d.velocity.pixelsPerSecond.dx;
    if (_drag.dx > w * 0.28 || vx > 900) {
      _swipe(true);
    } else if (_drag.dx < -w * 0.28 || vx < -900) {
      _swipe(false);
    } else {
      _animateTo(Offset.zero);
    }
  }

  Future<void> _animateTo(Offset to) async {
    _flyFrom = _drag;
    _flyTo = to;
    await _fly.forward(from: 0);
  }

  Future<void> _loadPerks() async {
    try {
      final p = await context.read<Session>().api.perks();
      if (mounted) setState(() => _perks = p);
    } catch (_) {}
  }

  Future<void> _swipe(bool like, {bool superLike = false}) async {
    if (_deck.isEmpty || _busy) return;
    final perks = _perks;
    if (like && perks?.likesLeft == 0) {
      _animateTo(Offset.zero);
      await _outOfLikes();
      return;
    }
    if (superLike && perks != null && !perks.freeSuperLike) {
      final first = _deck.first.fullName.split(' ').first;
      final ok = await confirmCoins(context,
          coins: perks.superLikePrice,
          title: 'Super Like $first?',
          body: '$first will see you at the top of her Discover with a gold star. ${perks.superLikePrice} coins.');
      if (!ok) return;
    }
    _busy = true;
    final w = MediaQuery.of(context).size.width;
    final p = _deck.first;
    await _animateTo(superLike
        ? Offset(0, -MediaQuery.of(context).size.height)
        : Offset((like ? 1 : -1) * w * 1.5, _drag.dy + 40));
    setState(() {
      _deck.removeAt(0);
      _drag = Offset.zero;
      _photo = 0;
    });
    _busy = false;
    if (like) {
      _like(p, superLike: superLike);
    } else {
      _lastSkipped = p;
      _skipped.add(p.userId);
      (await SharedPreferences.getInstance())
          .setStringList(_skippedKey, _skipped.toList());
    }
    if (_deck.length < 3 && !_noMore) _load();
  }

  Future<void> _like(Profile p, {bool superLike = false}) async {
    final s = context.read<Session>();
    try {
      final r = await s.api.sendInterest(p.userId, superLike: superLike);
      if (!mounted) return;
      if (r.matched) {
        await MatchScreen.show(context, r.profile ?? p);
      } else {
        showInfo(context, superLike ? '⭐ Super Like sent to ${p.fullName.split(' ').first}' : 'You liked ${p.fullName.split(' ').first} 💕');
      }
      if (superLike) s.refresh();
    } catch (e) {
      // Put the card back so nothing is lost
      if (mounted) setState(() => _deck.insert(0, p));
      if (mounted) await handlePaidError(context, e);
    }
    _loadPerks();
  }

  Future<void> _outOfLikes() async {
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.favorite_rounded, color: kRose, size: 52),
            const SizedBox(height: 10),
            const Text("You're out of likes for today", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('You get ${_perks?.freeLikesPerDay ?? 20} free likes every day. Get Premium for unlimited likes, or come back tomorrow.',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(16)),
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PremiumScreen())).then((_) => _loadPerks());
                  },
                  icon: const Icon(Icons.workspace_premium_rounded),
                  label: const Text('Get unlimited likes', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _rewind() async {
    final p = _lastSkipped;
    if (p == null) {
      showInfo(context, 'Nothing to rewind yet. Skip someone first.');
      return;
    }
    final price = _perks?.rewindPrice ?? 0;
    final ok = await confirmCoins(context,
        coins: price, title: 'Bring ${p.fullName.split(' ').first} back?', body: 'Undo your last skip for $price coins.');
    if (!ok || !mounted) return;
    final s = context.read<Session>();
    try {
      await s.api.rewind();
      s.refresh();
      _skipped.remove(p.userId);
      (await SharedPreferences.getInstance()).setStringList(_skippedKey, _skipped.toList());
      if (mounted) {
        setState(() {
          _deck.insert(0, p);
          _lastSkipped = null;
          _photo = 0;
        });
      }
    } catch (e) {
      if (mounted) await handlePaidError(context, e);
    }
  }

  void _openLikes() => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const LikesYouScreen()))
      .then((_) => (_loadPerks(), _load(reset: true)));

  void _openTopPicks() =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TopPicksScreen())).then((_) => _load(reset: true));

  void _openDetails(Profile p) => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ProfileDetailScreen(userId: p.userId, preview: p)));

  // ----- UI -----

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFE3EA), Color(0xFFFFF5F7), Colors.white],
          ),
        ),
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(children: [
                ShaderMask(
                  shaderCallback: (r) => kRomanceGradient.createShader(r),
                  child: const Text('Discover',
                      style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -0.5)),
                ),
                const SizedBox(width: 6),
                const PulsingHeart(size: 22),
                const Spacer(),
                if (_perks?.premium == true)
                  const PremiumBadge()
                else if (_perks?.likesLeft != null)
                  GestureDetector(
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const PremiumScreen()))
                        .then((_) => _loadPerks()),
                    child: Text('♥ ${_perks!.likesLeft} left',
                        style: const TextStyle(color: kRose, fontWeight: FontWeight.bold)),
                  ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _loading ? null : () => _load(reset: true),
                  icon: const Icon(Icons.refresh_rounded, color: kRose),
                ),
              ]),
            ),
            _perksBar(),
            Expanded(child: _body()),
            if (_deck.isNotEmpty) _buttons(),
            const SizedBox(height: 12),
          ]),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading && _deck.isEmpty)
      return const Center(child: PulsingHeart(size: 56));
    if (_error != null && _deck.isEmpty) {
      return _empty(Icons.wifi_off_rounded, 'Could not load profiles', _error!,
          'Try again', () => _load(reset: true));
    }
    if (_deck.isEmpty) {
      return _empty(
          Icons.favorite_border_rounded,
          "You've seen everyone for now",
          'New people join every day. Come back soon, or see the people you skipped again.',
          'See skipped profiles',
          _startOver);
    }
    final w = MediaQuery.of(context).size.width;
    final progress = (_drag.dx / (w * 0.35)).clamp(-1.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Stack(clipBehavior: Clip.none, children: [
        if (_deck.length > 1)
          Positioned.fill(
            child: Transform.scale(
              scale: 0.94 + 0.06 * progress.abs(),
              child:
                  Opacity(opacity: 0.85, child: _SwipeCard(profile: _deck[1])),
            ),
          ),
        Positioned.fill(
          child: GestureDetector(
            onPanUpdate: _onPanUpdate,
            onPanEnd: _onPanEnd,
            onTapUp: (d) {
              // Left third: previous photo, right third: next photo, middle: full profile
              final pics = _deck.first.allPhotos.length;
              final x = d.localPosition.dx / (w - 32);
              if (pics > 1 && x < 0.33) {
                setState(() => _photo = (_photo - 1).clamp(0, pics - 1));
              } else if (pics > 1 && x > 0.67) {
                setState(() => _photo = (_photo + 1).clamp(0, pics - 1));
              } else {
                _openDetails(_deck.first);
              }
            },
            child: Transform.translate(
              offset: _drag,
              child: Transform.rotate(
                angle: _drag.dx / w * 0.35,
                child: _SwipeCard(profile: _deck.first, likeAmount: progress, photo: _photo),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buttons() => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _RoundButton(icon: Icons.replay_rounded, color: kGold, size: 46, onTap: _rewind),
          const SizedBox(width: 14),
          _RoundButton(icon: Icons.close_rounded, color: Colors.blueGrey, size: 62, onTap: () => _swipe(false)),
          const SizedBox(width: 14),
          _RoundButton(icon: Icons.star_rounded, color: kGold, size: 52, onTap: () => _swipe(true, superLike: true)),
          const SizedBox(width: 14),
          _RoundButton(icon: Icons.favorite_rounded, color: kRose, size: 70, filled: true, onTap: () => _swipe(true)),
        ]),
      );

  /// "N like you" · "Top Picks" · likes left today
  Widget _perksBar() {
    final p = _perks;
    if (p == null) return const SizedBox(height: 4);
    // One line whose height follows the text size (large phone text no longer spills out).
    // Short labels so it fits most phones; scrolls sideways on very narrow ones.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
      child: Row(children: [
        _pill(
          icon: Icons.favorite_rounded,
          text: p.likedYou > 0 ? '${p.likedYou} like${p.likedYou == 1 ? 's' : ''} you' : 'Likes you',
          gradient: kRomanceGradient,
          onTap: _openLikes,
        ),
        _pill(icon: Icons.auto_awesome_rounded, text: 'Top Picks', gradient: kGoldGradient, onTap: _openTopPicks),
        _pill(
          icon: Icons.verified_rounded,
          text: _verifiedOnly ? 'Verified ✓' : 'Verified',
          gradient: _verifiedOnly ? const LinearGradient(colors: [Color(0xFF1D9BF0), Color(0xFF4FB6F5)]) : null,
          onTap: () {
            setState(() => _verifiedOnly = !_verifiedOnly);
            _load(reset: true);
          },
        ),
        _pill(
          icon: Icons.favorite_rounded,
          text: _myTypeOnly ? 'My type ✓' : 'My type',
          gradient: _myTypeOnly ? kRomanceGradient : null,
          onTap: () async {
            final prefs = context.read<Session>().me?.profile?.partnerPrefs ?? const {};
            if (!_myTypeOnly && prefs.values.every((v) => v.isEmpty)) {
              final go = await confirmDialog(
                  context,
                  'Set your type first',
                  'Tell us what you like (body type, style, party vibe, drinking…) in your profile, then we can show only people who fit.',
                  'Set my type');
              if (go == true && mounted) {
                await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ProfileFormScreen(isSignUp: false)));
              }
              return;
            }
            setState(() => _myTypeOnly = !_myTypeOnly);
            _load(reset: true);
          },
        ),
      ]),
    );
  }

  Widget _pill({required IconData icon, required String text, Gradient? gradient, required VoidCallback onTap}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              gradient: gradient,
              color: gradient == null ? Colors.white : null,
              borderRadius: BorderRadius.circular(18),
              border: gradient == null ? Border.all(color: kRose.withValues(alpha: 0.3)) : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: gradient == null ? kRose : Colors.white),
              const SizedBox(width: 5),
              Text(text,
                  style: TextStyle(color: gradient == null ? kRose : Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
            ]),
          ),
        ),
      );

  Widget _empty(IconData icon, String title, String text, String action,
          VoidCallback onTap) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: const BoxDecoration(
                  gradient: kRomanceGradient, shape: BoxShape.circle),
              child: Icon(icon, color: Colors.white, size: 44),
            ),
            const SizedBox(height: 18),
            Text(title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 18),
            OutlinedButton(onPressed: onTap, child: Text(action)),
          ]),
        ),
      );
}

/// Big photo card with name, age, job, city and shared interests.
class _SwipeCard extends StatelessWidget {
  final Profile profile;
  final double likeAmount; // -1 (nope) … 1 (like)
  final int photo;
  const _SwipeCard({required this.profile, this.likeAmount = 0, this.photo = 0});

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final initials = p.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((w) => w.isEmpty ? '' : w[0].toUpperCase())
        .join();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
              color: kRose.withValues(alpha: 0.22),
              blurRadius: 24,
              offset: const Offset(0, 12))
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(fit: StackFit.expand, children: [
          if (p.allPhotos.isNotEmpty)
            SmartPhoto(p.allPhotos[photo.clamp(0, p.allPhotos.length - 1)],
                key: ValueKey('${p.userId}-$photo'))
          else
            _placeholder(initials),
          if (p.allPhotos.length > 1)
            Positioned(
              top: 10,
              left: 14,
              right: 14,
              child: Row(children: [
                for (var i = 0; i < p.allPhotos.length; i++)
                  Expanded(
                    child: Container(
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: i == photo ? 1 : 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ]),
            ),
          // dark fade at the bottom so the text reads well
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.45, 1],
                colors: [Colors.transparent, Color(0xDD2A0A14)],
              ),
            ),
          ),
          if (p.superLikedMe)
            const Positioned(top: 22, left: 16, child: SuperLikeBadge(text: 'Super liked you')),
          if (p.fitsMyType)
            Positioned(
                top: p.superLikedMe ? 62 : 22,
                left: 16,
                child: const _Chip(icon: Icons.favorite_rounded, text: 'Your type')),
          if (p.match?.percent != null)
            Positioned(
              top: 22,
              right: 16,
              child: _Chip(
                  icon: Icons.auto_awesome, text: '${p.match!.percent}% vibe'),
            ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 20,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (p.photosBlurred) ...[const PrivatePhotoNote(), const SizedBox(height: 8)],
              Row(children: [
                Flexible(
                  child: Text('${p.fullName.split(' ').first}, ${p.age}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                ),
                if (p.verified) ...[const SizedBox(width: 8), const VerifiedBadge(size: 24)],
              ]),
              const SizedBox(height: 6),
              if (p.workVerified != null) ...[WorkBadge(domain: p.workVerified!), const SizedBox(height: 6)],
              _line(Icons.work_rounded, p.occupation),
              _line(Icons.location_on_rounded, p.location),
              if (p.lifestyle.isNotEmpty)
                _line(Icons.spa_rounded, [
                  p.lifestyle['bodyType'],
                  p.lifestyle['style'],
                  if (p.lifestyle['drinks'] != null)
                    p.lifestyle['drinks'] == 'Never' ? 'No drinks' : 'Drinks ${p.lifestyle['drinks']!.toLowerCase()}',
                  if (p.lifestyle['partying'] == 'Every weekend') 'Party lover',
                ].whereType<String>().join(' · ')),
              if (p.interests.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final i in p.interests.take(4))
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35)),
                      ),
                      child: Text(i,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 12)),
                    ),
                ]),
              ],
            ]),
          ),
          if (likeAmount > 0.05)
            Positioned(
                top: 36,
                left: 24,
                child:
                    _Stamp('LIKE', const Color(0xFF2EC27E), likeAmount, -0.35)),
          if (likeAmount < -0.05)
            Positioned(
                top: 36,
                right: 24,
                child:
                    _Stamp('NOPE', const Color(0xFFE5484D), -likeAmount, 0.35)),
        ]),
      ),
    );
  }

  Widget _placeholder(String initials) => DecoratedBox(
        decoration: const BoxDecoration(gradient: kRomanceGradient),
        child: Stack(children: [
          const Positioned.fill(child: FloatingHearts(count: 10)),
          Center(
            child: Text(initials,
                style: TextStyle(
                    fontSize: 96,
                    fontWeight: FontWeight.w900,
                    color: Colors.white.withValues(alpha: 0.9))),
          ),
        ]),
      );

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(children: [
          Icon(icon, size: 16, color: Colors.white70),
          const SizedBox(width: 6),
          Expanded(
              child: Text(text,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 15))),
        ]),
      );
}

class _Stamp extends StatelessWidget {
  final String text;
  final Color color;
  final double amount;
  final double angle;
  const _Stamp(this.text, this.color, this.amount, this.angle);

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: amount.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: angle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
                border: Border.all(color: color, width: 4),
                borderRadius: BorderRadius.circular(10)),
            child: Text(text,
                style: TextStyle(
                    color: color,
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2)),
          ),
        ),
      );
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Chip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: kRose),
          const SizedBox(width: 4),
          Text(text,
              style: const TextStyle(
                  color: kRose, fontWeight: FontWeight.bold, fontSize: 13)),
        ]),
      );
}

class _RoundButton extends StatefulWidget {
  final IconData icon;
  final Color color;
  final double size;
  final bool filled;
  final VoidCallback onTap;
  const _RoundButton(
      {required this.icon,
      required this.color,
      required this.size,
      required this.onTap,
      this.filled = false});

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) {
        setState(() => _down = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.88 : 1,
        duration: const Duration(milliseconds: 120),
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: widget.filled ? kRomanceGradient : null,
            color: widget.filled ? null : Colors.white,
            boxShadow: [
              BoxShadow(
                  color: widget.color.withValues(alpha: 0.3),
                  blurRadius: 16,
                  offset: const Offset(0, 6))
            ],
          ),
          child: Icon(widget.icon,
              color: widget.filled ? Colors.white : widget.color,
              size: widget.size * 0.48),
        ),
      ),
    );
  }
}
