import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/fx.dart';
import 'chat_screen.dart';

/// Chats tab: everyone I've matched with, newest conversation first.
class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  List<ChatSummary>? _chats;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await context.read<Session>().api.chats();
      if (mounted) setState(() => (_chats = c, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _open(ChatSummary c) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(userId: c.profile.userId, preview: c.profile)));
    _load();
  }

  String _when(DateTime? t) {
    if (t == null) return '';
    final now = DateTime.now();
    if (DateUtils.isSameDay(t, now)) return DateFormat('h:mm a').format(t);
    if (now.difference(t).inDays < 7) return DateFormat('EEE').format(t);
    return DateFormat('d MMM').format(t);
  }

  @override
  Widget build(BuildContext context) {
    final chats = _chats;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const DecoratedBox(decoration: BoxDecoration(gradient: kRomanceGradient)),
        title: const Text('Chats', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: chats == null
            ? ListView(children: [
                SizedBox(
                  height: 300,
                  child: Center(child: _error != null ? Text(_error!) : const PulsingHeart(size: 44)),
                ),
              ])
            : chats.isEmpty
                ? ListView(padding: const EdgeInsets.all(32), children: [
                    const SizedBox(height: 60),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(22),
                        decoration: const BoxDecoration(gradient: kRomanceGradient, shape: BoxShape.circle),
                        child: const Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 40),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text('No chats yet', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    const Text('When you and someone like each other, you can chat here.',
                        textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                  ])
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: chats.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, indent: 84),
                    itemBuilder: (_, i) {
                      final c = chats[i];
                      final first = c.profile.fullName.split(' ').first;
                      final preview = !c.unlocked
                          ? (c.unread > 0 ? '💌 New message · unlock to read' : '🔒 Unlock chat · ${c.price} coins')
                          : c.lastText == null
                              ? 'Say hi to $first 👋'
                              : '${c.lastFromMe ? 'You: ' : ''}${c.lastText}';
                      return ListTile(
                        onTap: () => _open(c),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        leading: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: c.unread > 0 ? kRomanceGradient : null,
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                            child: Avatar(url: c.profile.photoUrl, name: c.profile.fullName, radius: 26),
                          ),
                        ),
                        title: Text(c.profile.fullName,
                            style: TextStyle(fontWeight: c.unread > 0 ? FontWeight.w800 : FontWeight.w600)),
                        subtitle: Text(preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: c.unread > 0 ? Colors.black87 : Colors.black54,
                                fontWeight: c.unread > 0 ? FontWeight.w600 : FontWeight.normal)),
                        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(_when(c.lastAt), style: const TextStyle(fontSize: 12, color: Colors.black45)),
                          const SizedBox(height: 4),
                          if (c.unread > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(gradient: kRomanceGradient, borderRadius: BorderRadius.circular(10)),
                              child: Text('${c.unread}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                            )
                          else if (!c.unlocked)
                            const Icon(Icons.lock_rounded, size: 16, color: kRose),
                        ]),
                      );
                    },
                  ),
      ),
    );
  }
}
