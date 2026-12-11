import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/payment_flow.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/smart_photo.dart';
import '../widgets/fx.dart';
import 'match_screen.dart';
import '../widgets/avatar.dart';
import 'call_screen.dart';
import 'chat_screen.dart';
import '../widgets/safety_menu.dart';
import 'profile_form_screen.dart';
import 'wallet_screen.dart';

/// Full profile with a "Send interest" button. The phone number appears once
/// both sides are connected (an interest was accepted).
class ProfileDetailScreen extends StatefulWidget {
  final String userId;
  final Profile? preview;
  const ProfileDetailScreen({super.key, required this.userId, this.preview});

  @override
  State<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

class _ProfileDetailScreenState extends State<ProfileDetailScreen> {
  int _photoIndex = 0;
  Profile? _p;
  Wallet? _wallet;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _p = widget.preview;
    _load();
  }

  Future<void> _load() async {
    final session = context.read<Session>();
    final api = session.api;
    try {
      final p = await api.getProfile(widget.userId);
      if (mounted) setState(() => _p = p);
      if (p.interest?.connected == true && session.me?.isAdmin != true) {
        final w = await api.wallet();
        if (mounted) setState(() => _wallet = w);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _sendInterest() async {
    final message = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final ctrl = TextEditingController();
        return AlertDialog(
          title: Text('Send interest to ${_p!.fullName.split(' ').first}?'),
          content: TextField(
            controller: ctrl,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(
                hintText: 'Add a short message (optional)'),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, ctrl.text),
                child: const Text('Send')),
          ],
        );
      },
    );
    if (message == null || !mounted) return;
    setState(() => _busy = true);
    final api = context.read<Session>().api;
    try {
      final r = await api.sendInterest(widget.userId, message: message);
      if (!mounted) return;
      if (r.matched) {
        await MatchScreen.show(context, r.profile ?? _p!);
      } else {
        showInfo(context, 'Interest sent 💕');
      }
      await _load();
    } on ApiException catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _respond(String id, String status) async {
    setState(() => _busy = true);
    try {
      await context.read<Session>().api.respondInterest(id, status);
      if (mounted && status == 'ACCEPTED' && _p != null)
        await MatchScreen.show(context, _p!);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final isAdmin = context.read<Session>().me?.isAdmin == true;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          if (p != null && !isAdmin && p.userId != context.read<Session>().me?.id)
            SafetyMenuButton(profile: p, color: Colors.white, onBlocked: () => Navigator.of(context).pop()),
        ],
      ),
      body: p == null
          ? const Center(child: PulsingHeart(size: 48))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    _hero(p),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const SizedBox(height: 16),
                    if (!isAdmin) _interestBox(p),
                    const SizedBox(height: 16),
                    if (!isAdmin && p.fitsMyType) ...[
                      _banner(Icons.favorite_rounded, kRose,
                          '${p.fullName.split(' ').first} is just your type: fits everything you picked for your ideal partner.'),
                      const SizedBox(height: 12),
                    ],
                    if (!isAdmin && p.match != null) ...[
                      _matchCard(p),
                      const SizedBox(height: 12)
                    ],
                    if (p.interests.isNotEmpty) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Interests',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: kRose,
                                        fontSize: 16)),
                                const SizedBox(height: 10),
                                Wrap(spacing: 8, runSpacing: 8, children: [
                                  for (final i in p.interests)
                                    Chip(
                                      label: Text(i),
                                      backgroundColor: (p.match?.sharedInterests
                                                  .contains(i) ??
                                              false)
                                          ? kRose.withValues(alpha: 0.15)
                                          : null,
                                    ),
                                ]),
                              ]),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (p.lifestyle.isNotEmpty) ...[
                      _infoCard('Lifestyle', [
                        for (final e in kLifestyleLabels.entries)
                          if (p.lifestyle[e.key] != null) (e.value, p.lifestyle[e.key]!),
                      ]),
                      const SizedBox(height: 12),
                    ],
                    _infoCard('Basic details', [
                      ('Gender', p.genderLabel),
                      (
                        'Date of birth',
                        DateFormat('d MMM yyyy')
                            .format(DateTime.parse(p.dateOfBirth))
                      ),
                      (
                        'Caste',
                        p.subCaste == null
                            ? p.caste
                            : '${p.caste} (${p.subCaste})'
                      ),
                      if (p.heightCm != null) ('Height', '${p.heightCm} cm'),
                      ('Occupation', p.occupation),
                      if (p.education != null) ('Education', p.education!),
                      ('Location', p.location),
                      if (p.phone != null) ('Phone', p.phone!),
                    ]),
                    const SizedBox(height: 12),
                    _textCard('Family', p.familyDescription),
                    if (p.about != null) ...[
                      const SizedBox(height: 12),
                      _textCard('About', p.about!)
                    ],
                      ]),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _interestBox(Profile p) {
    final i = p.interest;
    if (i == null) return const SizedBox.shrink();
    if (i.connected) {
      final price = p.contact?.price ?? 0;
      final w = _wallet;
      String rateText(int r) => r == 0 ? 'Free' : '$r coins';
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _banner(Icons.check_circle, Colors.green,
            "It's a match! Chat, call in the app or unlock the phone number."),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(userId: p.userId, preview: p))),
          icon: const Icon(Icons.chat_bubble_rounded),
          label: Text('Chat with ${p.fullName.split(' ').first}'),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _startCall('VOICE'),
              icon: const Icon(Icons.call),
              label: Text(w == null
                  ? 'Voice call'
                  : 'Voice · ${rateText(w.voiceRate)}'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _startCall('VIDEO'),
              icon: const Icon(Icons.videocam),
              label: Text(w == null
                  ? 'Video call'
                  : 'Video · ${rateText(w.videoRate)}'),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        if (p.phone != null)
          _banner(Icons.phone, kRose, 'Phone: ${p.phone}')
        else
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48)),
            onPressed: _busy ? null : _unlockPhone,
            icon: const Icon(Icons.lock_open),
            label: Text(price > 0
                ? 'View phone number · ₹${rupees(price)}'
                : 'View phone number (free)'),
          ),
      ]);
    }
    if (i.received?.status == 'PENDING') {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            const Text('This person sent you an interest'),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                  child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _respond(i.received!.id, 'DECLINED'),
                      child: const Text('Decline'))),
              const SizedBox(width: 12),
              Expanded(
                  child: FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _respond(i.received!.id, 'ACCEPTED'),
                      child: const Text('Accept'))),
            ]),
          ]),
        ),
      );
    }
    if (i.sent != null) {
      final declined = i.sent!.status == 'DECLINED';
      return _banner(
          declined ? Icons.block : Icons.schedule,
          declined ? Colors.grey : kCoral,
          declined
              ? 'Your interest was declined'
              : 'Interest sent – waiting for a reply');
    }
    return FilledButton.icon(
      onPressed: _busy ? null : _sendInterest,
      icon: const Icon(Icons.favorite),
      label: const Text('Send interest'),
    );
  }

  /// Header: a photo slider when the member has photos, otherwise the
  /// gradient with floating hearts. Name, age, job and the work badge on top.
  Widget _hero(Profile p) {
    final top = MediaQuery.of(context).padding.top;
    final pics = p.allPhotos;
    final info = Column(mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Flexible(
          child: Text('${p.fullName}, ${p.age}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800,
                  shadows: [Shadow(color: Color(0x66000000), blurRadius: 8)])),
        ),
        if (p.verified) ...[const SizedBox(width: 8), const VerifiedBadge(size: 22)],
      ]),
      const SizedBox(height: 4),
      Text('${p.occupation} · ${p.location}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 15, shadows: [Shadow(color: Color(0x66000000), blurRadius: 8)])),
      if (p.workVerified != null) ...[const SizedBox(height: 8), WorkBadge(domain: p.workVerified!)],
    ]);
    if (pics.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: const BoxDecoration(
          gradient: kRomanceGradient,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
          child: Stack(children: [
            const Positioned.fill(child: FloatingHearts(count: 12)),
            Padding(
              padding: EdgeInsets.fromLTRB(20, top + 48, 20, 28),
              child: Column(children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: Colors.white, width: 4),
                    boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 18, offset: Offset(0, 8))],
                  ),
                  child: Avatar(url: p.photoUrl, name: p.fullName, radius: 62),
                ),
                const SizedBox(height: 14),
                info,
              ]),
            ),
          ]),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      height: MediaQuery.of(context).size.width * 1.15 + top,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
        child: Stack(fit: StackFit.expand, children: [
          PageView.builder(
            itemCount: pics.length,
            onPageChanged: (i) => setState(() => _photoIndex = i),
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => _openPhoto(pics, i),
              child: SmartPhoto(pics[i]),
            ),
          ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.18, 0.6, 1],
                  colors: [Color(0x66000000), Colors.transparent, Colors.transparent, Color(0xCC2A0A14)],
                ),
              ),
            ),
          ),
          if (pics.length > 1)
            Positioned(
              top: top + 8,
              left: 60,
              right: 60,
              child: Row(children: [
                for (var i = 0; i < pics.length; i++)
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: i == _photoIndex ? 1 : 0.45),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ]),
            ),
          if (p.photosBlurred) const Center(child: IgnorePointer(child: PrivatePhotoNote())),
          Positioned(left: 20, right: 20, bottom: 24, child: IgnorePointer(child: info)),
        ]),
      ),
    );
  }

  void _openPhoto(List<String> pics, int start) {
    final isAdmin = context.read<Session>().me?.isAdmin == true;
    final page = PageController(initialPage: start);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          actions: [
            // Admins can take down a bad or random photo
            if (isAdmin)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Remove this photo'),
                onPressed: () async {
                  final url = pics[(page.page ?? start.toDouble()).round()];
                  try {
                    await context.read<Session>().api.adminRemovePhoto(widget.userId, url);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    if (mounted) showInfo(context, 'Photo removed');
                    await _load();
                  } catch (e) {
                    if (ctx.mounted) showError(ctx, e);
                  }
                },
              ),
          ],
        ),
        body: PageView.builder(
          controller: page,
          itemCount: pics.length,
          itemBuilder: (_, i) => InteractiveViewer(child: Center(child: Image.network(pics[i]))),
        ),
      ),
    ));
  }

  /// Vibe match: a locked teaser with the coin price, or the full result.
  Widget _matchCard(Profile p) {
    final m = p.match!;
    final first = p.fullName.split(' ').first;
    if (!m.available) {
      if (m.reason == 'ADD_YOURS') {
        return _banner(Icons.auto_awesome, kRose,
            'Add your interests and vibe to see how well you match with $first.',
            action: TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(
                      builder: (_) => const ProfileFormScreen(isSignUp: false)))
                  .then((_) => _load()),
              child: const Text('Add now'),
            ));
      }
      return _banner(Icons.hourglass_empty, Colors.grey,
          '$first has not added interests yet, so the vibe match is not ready.');
    }
    if (!m.unlocked) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [
            kRose.withValues(alpha: 0.10),
            kCoral.withValues(alpha: 0.14)
          ]),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(children: [
          Row(children: [
            const AnimatedMatchRing(percent: null, size: 80),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Vibe match',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 17)),
                    const SizedBox(height: 4),
                    Text(
                        'See how well your interests and vibe match with $first, what you share, and an AI insight on why you might click.',
                        style: const TextStyle(
                            color: Colors.black54, fontSize: 13)),
                  ]),
            ),
          ]),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : () => _unlockMatch(m.price),
            icon: const Icon(Icons.auto_awesome),
            label: Text('See vibe match · ${m.price} coins'),
          ),
        ]),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            AnimatedMatchRing(percent: m.percent, size: 96),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Vibe match',
                        style: TextStyle(color: Colors.black54)),
                    Text(m.label ?? '',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: kRose)),
                    if (m.sharedInterests.isNotEmpty)
                      Text('You both like ${m.sharedInterests.join(', ')}',
                          style: const TextStyle(fontSize: 13)),
                  ]),
            ),
          ]),
          if (m.highlights.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final h in m.highlights)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  const Icon(Icons.check_circle, color: kRose, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(h)),
                ]),
              ),
          ],
          if (m.differences.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final d in m.differences)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  const Icon(Icons.swap_horiz, color: Colors.black45, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(d,
                          style: const TextStyle(color: Colors.black54))),
                ]),
              ),
          ],
          if (m.summary != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: kBlush, borderRadius: BorderRadius.circular(12)),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.auto_awesome, color: kCoral, size: 20),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(m.summary!,
                        style: const TextStyle(fontStyle: FontStyle.italic))),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  Future<void> _unlockMatch(int price) async {
    final first = _p!.fullName.split(' ').first;
    if (price > 0) {
      final ok = await confirmDialog(
          context,
          'See your vibe match?',
          '$price coins will be used to see your match with $first. You only pay once for this profile.',
          'Use $price coins');
      if (ok != true || !mounted) return;
    }
    final session = context.read<Session>();
    setState(() => _busy = true);
    try {
      await session.api.unlockMatch(widget.userId);
      session.setMe(await session.api.getMe()); // refresh the coin balance
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 402) {
        final buy = await confirmDialog(
            context, 'Not enough coins', e.message, 'Buy coins');
        if (buy == true && mounted) {
          await Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const WalletScreen()));
        }
      } else {
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startCall(String type) async {
    final api = context.read<Session>().api;
    setState(() => _busy = true);
    try {
      final call = await api.startCall(widget.userId, type);
      if (!mounted) return;
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => CallScreen(call: call)));
      final w = await api.wallet();
      if (mounted) setState(() => _wallet = w);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 402) {
        final buy = await confirmDialog(
            context, 'Not enough coins', e.message, 'Buy coins');
        if (buy == true && mounted) {
          await Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const WalletScreen()));
          final w = await api.wallet();
          if (mounted) setState(() => _wallet = w);
        }
      } else {
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Pays (if needed) and reveals the phone number.
  Future<void> _unlockPhone() async {
    final api = context.read<Session>().api;
    setState(() => _busy = true);
    try {
      final r = await api.startContactUnlock(widget.userId);
      if (r['unlocked'] != true) {
        if (!mounted) return;
        final ok = await completePayment(context, api,
            paymentId: r['paymentId'],
            amount: r['amount'],
            payUrl: r['payUrl'],
            devMode: r['devMode'] == true);
        if (!ok) return;
        if (mounted) showInfo(context, 'Payment successful');
      }
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _banner(IconData icon, Color color, String text, {Widget? action}) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
          if (action != null) action,
        ]),
      );

  Widget _infoCard(String title, List<(String, String)> rows) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: kRose, fontSize: 16)),
            const SizedBox(height: 8),
            for (final (k, v) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                          width: 120,
                          child: Text(k,
                              style: const TextStyle(color: Colors.black54))),
                      Expanded(child: Text(v)),
                    ]),
              ),
          ]),
        ),
      );

  Widget _textCard(String title, String text) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: kRose, fontSize: 16)),
            const SizedBox(height: 8),
            Text(text),
          ]),
        ),
      );
}
