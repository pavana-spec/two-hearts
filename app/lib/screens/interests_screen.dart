import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';
import 'likes_you_screen.dart';
import 'match_screen.dart';
import '../widgets/profile_card.dart';
import 'profile_detail_screen.dart';

/// Interests received (accept / decline) and sent (status).
class InterestsScreen extends StatelessWidget {
  const InterestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Interests'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: kCoral,
            tabs: [Tab(text: 'Received'), Tab(text: 'Sent')],
          ),
        ),
        body: const TabBarView(children: [
          _InterestList(type: 'received'),
          _InterestList(type: 'sent')
        ]),
      ),
    );
  }
}

class _InterestList extends StatefulWidget {
  final String type;
  const _InterestList({required this.type});

  @override
  State<_InterestList> createState() => _InterestListState();
}

class _InterestListState extends State<_InterestList> {
  List<InterestItem>? _items;
  String? _error;
  int _hiddenLikes = 0; // likes waiting in "Likes you" (shown blurred for men)

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = context.read<Session>().api;
      final items = await api.interests(widget.type);
      var hidden = 0;
      if (widget.type == 'received') {
        try {
          final likes = await api.likes();
          hidden = likes.likes.where((l) => !l.revealed).length;
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _items = items;
          _hiddenLikes = hidden;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _respond(InterestItem item, String status) async {
    try {
      await context.read<Session>().api.respondInterest(item.id, status);
      if (!mounted) return;
      if (status == 'ACCEPTED') {
        await MatchScreen.show(context, item.profile);
      } else {
        showInfo(context, 'Declined');
      }
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null)
      return Center(
          child: TextButton(
              onPressed: _load, child: Text('$_error\nTap to retry')));
    if (_items == null) return const Center(child: CircularProgressIndicator());
    if (_items!.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_hiddenLikes > 0) _likesBanner(),
          const SizedBox(height: 100),
          Center(
              child: Text(widget.type == 'received'
                  ? (_hiddenLikes > 0
                      ? 'Tap above to see who liked you and like them back.'
                      : 'No interests yet. Complete your profile and add a photo to get noticed.')
                  : 'You have not sent any interests yet.')),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(children: [
            if (_hiddenLikes > 0) Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: _likesBanner()),
            Expanded(child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _items!.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final item = _items![i];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ProfileCard(
                    profile: item.profile,
                    trailing: _StatusChip(item.status),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ProfileDetailScreen(
                              userId: item.profile.userId,
                              preview: item.profile)));
                      _load();
                    },
                  ),
                  if (item.message != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                      child: Text('“${item.message}”',
                          style: const TextStyle(fontStyle: FontStyle.italic)),
                    ),
                  if (item.status == 'ACCEPTED' && item.profile.phone != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                      child: Text('Phone: ${item.profile.phone}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  if (widget.type == 'received' && item.status == 'PENDING')
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        Expanded(
                            child: OutlinedButton(
                                onPressed: () => _respond(item, 'DECLINED'),
                                child: const Text('Decline'))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: FilledButton(
                                onPressed: () => _respond(item, 'ACCEPTED'),
                                child: const Text('Accept'))),
                      ]),
                    ),
                ],
              );
            },
          )),
          ]),
        ),
      ),
    );
  }

  Widget _likesBanner() => GestureDetector(
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const LikesYouScreen()))
            .then((_) => _load()),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(gradient: kRomanceGradient, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            const Icon(Icons.favorite_rounded, color: Colors.white, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '$_hiddenLikes ${_hiddenLikes == 1 ? 'person' : 'people'} liked you · see who',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white),
          ]),
        ),
      );
}

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip(this.status);

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'ACCEPTED' => ('Accepted', Colors.green.shade700),
      'DECLINED' => ('Declined', Colors.grey.shade700),
      _ => ('Pending', const Color(0xFF8A6D00)),
    };
    return Chip(
      label: Text(label, style: TextStyle(color: color, fontSize: 12)),
      backgroundColor: color.withValues(alpha: 0.12),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }
}
