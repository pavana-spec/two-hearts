import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/coins.dart';
import '../widgets/fx.dart';
import '../widgets/safety_menu.dart';
import 'profile_detail_screen.dart';
import 'wallet_screen.dart';

/// One-to-one chat with a match. Women chat free; men unlock each chat once with coins.
class ChatScreen extends StatefulWidget {
  final String userId;
  final Profile? preview;
  const ChatScreen({super.key, required this.userId, this.preview});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  ChatThread? _thread;
  final List<ChatMessage> _messages = [];
  String? _error;
  bool _busy = false;
  bool _sending = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    // New messages arrive every few seconds while the chat is open
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final t = await context.read<Session>().api.chat(widget.userId);
      if (!mounted) return;
      setState(() {
        _thread = t;
        _error = null;
        _messages
          ..clear()
          ..addAll(t.messages);
      });
      _toBottom();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _refresh() async {
    final t = _thread;
    if (t == null || !t.unlocked || _sending) return;
    try {
      // Re-read everything so "seen" ticks update too (chats are short)
      final fresh = await context.read<Session>().api.chat(widget.userId);
      if (!mounted) return;
      final grew = fresh.messages.length != _messages.length;
      setState(() => _messages
        ..clear()
        ..addAll(fresh.messages));
      if (grew) _toBottom();
    } catch (_) {}
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent + 80,
              duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  Future<void> _unlock() async {
    final t = _thread!;
    final first = t.profile.fullName.split(' ').first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Chat with $first?'),
        content: Text('${t.price} coins will be used to unlock this chat. You pay only once for $first, then chat as much as you like.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Use ${t.price} coins')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final s = context.read<Session>();
    try {
      await s.api.unlockChat(widget.userId);
      await s.refresh();
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 402) {
        showError(context, e);
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen()));
      } else {
        showError(context, e);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _gift() async {
    final s = context.read<Session>();
    List<Gift> gifts;
    try {
      gifts = (await s.api.perks()).gifts;
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (!mounted) return;
    final first = _thread!.profile.fullName.split(' ').first;
    final gift = await showModalBottomSheet<Gift>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Send $first a gift 🎁', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('You have ${s.me?.coinBalance ?? 0} coins', style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.78,
              children: [
                for (final g in gifts)
                  InkWell(
                    onTap: () => Navigator.pop(ctx, g),
                    borderRadius: BorderRadius.circular(18),
                    child: Ink(
                      decoration: BoxDecoration(color: kBlush, borderRadius: BorderRadius.circular(18)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(g.emoji, style: const TextStyle(fontSize: 34)),
                        const SizedBox(height: 4),
                        Text(g.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          const Icon(Icons.monetization_on, color: kCoin, size: 13),
                          Text(' ${g.coins}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ]),
                      ]),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      ),
    );
    if (gift == null || !mounted) return;
    setState(() => _sending = true);
    try {
      final r = await s.api.sendGift(widget.userId, gift.id);
      s.refresh();
      setState(() => _messages.add(r.message));
      _toBottom();
      if (mounted) _celebrate(gift.emoji);
    } catch (e) {
      if (mounted) await handlePaidError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Big gift emoji that pops and floats up with confetti.
  void _celebrate(String emoji) {
    showGeneralDialog(
      context: context,
      barrierColor: Colors.black26,
      barrierDismissible: true,
      barrierLabel: 'gift',
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (ctx, _, __) {
        Future.delayed(const Duration(milliseconds: 1600), () {
          if (ctx.mounted && Navigator.of(ctx).canPop()) Navigator.of(ctx).pop();
        });
        return Stack(children: [
          const Positioned.fill(child: ConfettiBurst(pieces: 70)),
          Center(child: Text(emoji, style: const TextStyle(fontSize: 120, decoration: TextDecoration.none))),
        ]);
      },
      transitionBuilder: (_, a, __, child) => ScaleTransition(
        scale: CurvedAnimation(parent: a, curve: Curves.elasticOut),
        child: FadeTransition(opacity: a, child: child),
      ),
    );
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final m = await context.read<Session>().api.sendMessage(widget.userId, text);
      _text.clear();
      setState(() => _messages.add(m));
      _toBottom();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _thread?.profile ?? widget.preview;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const DecoratedBox(decoration: BoxDecoration(gradient: kRomanceGradient)),
        titleSpacing: 0,
        actions: [
          if (p != null) SafetyMenuButton(profile: p, color: Colors.white, onBlocked: () => Navigator.of(context).pop()),
        ],
        title: p == null
            ? const Text('Chat')
            : InkWell(
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => ProfileDetailScreen(userId: p.userId, preview: p))),
                child: Row(children: [
                  Container(
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                    padding: const EdgeInsets.all(2),
                    child: Avatar(url: p.photoUrl, name: p.fullName, radius: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.fullName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      Text(p.occupation, style: const TextStyle(fontSize: 12, color: Colors.white70), overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ]),
              ),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF0F3), Colors.white]),
        ),
        child: _body(),
      ),
    );
  }

  Widget _body() {
    if (_error != null && _thread == null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)));
    }
    final t = _thread;
    if (t == null) return const Center(child: PulsingHeart(size: 44));
    if (!t.unlocked) return _locked(t);
    return Column(children: [
      Expanded(
        child: _messages.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const PulsingHeart(size: 48),
                    const SizedBox(height: 12),
                    Text('Say hi to ${t.profile.fullName.split(' ').first} 👋',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text('Ask about ${t.profile.interests.isNotEmpty ? t.profile.interests.first.toLowerCase() : 'their weekend'}!',
                        style: const TextStyle(color: Colors.black54)),
                  ]),
                ),
              )
            : ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                itemCount: _messages.length,
                itemBuilder: (_, i) {
                  final m = _messages[i];
                  final prev = i > 0 ? _messages[i - 1] : null;
                  final newDay = prev == null || !DateUtils.isSameDay(prev.createdAt, m.createdAt);
                  return Column(children: [
                    if (newDay) _dayChip(m.createdAt),
                    _Bubble(message: m, isLastMine: m.fromMe && i == _messages.lastIndexWhere((x) => x.fromMe)),
                  ]);
                },
              ),
      ),
      SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: kRose.withValues(alpha: 0.08), blurRadius: 10)]),
          child: Row(children: [
            IconButton(
              tooltip: 'Send a gift',
              onPressed: _sending ? null : _gift,
              icon: const Icon(Icons.card_giftcard_rounded, color: kRose, size: 28),
            ),
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Type a message…',
                  counterText: '',
                  filled: true,
                  fillColor: kBlush,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: _send,
              child: Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(gradient: kRomanceGradient, shape: BoxShape.circle),
                child: _sending
                    ? const Padding(padding: EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_rounded, color: Colors.white, size: 22),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }

  Widget _dayChip(DateTime d) {
    final now = DateTime.now();
    final label = DateUtils.isSameDay(d, now)
        ? 'Today'
        : DateUtils.isSameDay(d, now.subtract(const Duration(days: 1)))
            ? 'Yesterday'
            : DateFormat('d MMM yyyy').format(d);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
        child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
      ),
    );
  }

  Widget _locked(ChatThread t) {
    final first = t.profile.fullName.split(' ').first;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: GlassCard(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(alignment: Alignment.bottomRight, children: [
              Avatar(url: t.profile.photoUrl, name: t.profile.fullName, radius: 46),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(gradient: kRomanceGradient, shape: BoxShape.circle),
                child: const Icon(Icons.lock_rounded, color: Colors.white, size: 18),
              ),
            ]),
            const SizedBox(height: 14),
            Text('Chat with $first', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            if (t.waiting > 0)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: kRose.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                child: Text('💌 $first sent you ${t.waiting} message${t.waiting == 1 ? '' : 's'}',
                    style: const TextStyle(color: kRose, fontWeight: FontWeight.bold)),
              ),
            Text('Unlock once and chat with $first as much as you like.',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy ? null : _unlock,
                icon: const Icon(Icons.chat_bubble_rounded),
                label: Text('Unlock chat · ${t.price} coins'),
              ),
            ),
            const SizedBox(height: 6),
            Text('You have ${context.watch<Session>().me?.coinBalance ?? 0} coins',
                style: const TextStyle(fontSize: 12, color: Colors.black45)),
          ]),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage message;
  final bool isLastMine;
  const _Bubble({required this.message, required this.isLastMine});

  @override
  Widget build(BuildContext context) {
    final mine = message.fromMe;
    final time = DateFormat('h:mm a').format(message.createdAt);
    if (message.gift != null) {
      final parts = message.text.split(' ');
      final emoji = parts.first;
      final name = parts.skip(1).join(' ');
      return Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFFF3D6), Color(0xFFFFE0E8)]),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: kGold.withValues(alpha: 0.6), width: 1.5),
            boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.25), blurRadius: 12)],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.4, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Text(emoji, style: const TextStyle(fontSize: 52)),
            ),
            const SizedBox(height: 4),
            Text(mine ? 'You sent a $name' : 'Sent you a $name 💝',
                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF8E1238))),
            if (!mine && message.points > 0)
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(10)),
                child: Text('+${message.points} reward points',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            Text(time, style: const TextStyle(fontSize: 10, color: Colors.black45)),
          ]),
        ),
      );
    }
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 7),
          decoration: BoxDecoration(
            gradient: mine ? const LinearGradient(colors: [kRose, Color(0xFFF2557A)]) : null,
            color: mine ? null : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(mine ? 20 : 6),
              bottomRight: Radius.circular(mine ? 6 : 20),
            ),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6, offset: const Offset(0, 2))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            Text(message.text, style: TextStyle(color: mine ? Colors.white : Colors.black87, fontSize: 15)),
            const SizedBox(height: 3),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(time, style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : Colors.black45)),
              if (mine && isLastMine) ...[
                const SizedBox(width: 4),
                Text(message.read ? 'Seen' : 'Sent', style: const TextStyle(fontSize: 10, color: Colors.white70)),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}
