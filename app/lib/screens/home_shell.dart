import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';
import 'admin_screen.dart';
import 'chats_screen.dart';
import 'discover_screen.dart';
import 'incoming_call_screen.dart';
import 'interests_screen.dart';
import 'my_profile_screen.dart';
import 'search_screen.dart';

/// Bottom tabs: Discover (swipe), Search, Interests, My profile, and Admin for admins.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  int _chatsVersion = 0; // bumps when the Chats tab is opened so it reloads
  int _interestsVersion = 0; // same for Interests, so new likes show straight away
  Timer? _incomingPoll;
  final Set<String> _seenCalls = {};
  bool _showingCall = false;

  @override
  void initState() {
    super.initState();
    // While the app is open, check every few seconds whether someone is calling.
    _incomingPoll =
        Timer.periodic(const Duration(seconds: 4), (_) => _checkIncoming());
    // Free daily coins: offered once a day when the app opens
    WidgetsBinding.instance.addPostFrameCallback((_) => _offerDailyBonus());
  }

  Future<void> _offerDailyBonus() async {
    final s = context.read<Session>();
    final me = s.me;
    if (me == null || me.isAdmin || !me.isApproved || !me.profileComplete) return;
    try {
      final perks = await s.api.perks();
      if (!perks.dailyBonusAvailable || !mounted) return;
      final claim = await showDialog<bool>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          child: Stack(alignment: Alignment.center, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: const BoxDecoration(gradient: kGoldGradient, shape: BoxShape.circle),
                  child: const Icon(Icons.redeem_rounded, color: Colors.white, size: 44),
                ),
                const SizedBox(height: 14),
                const Text('Your daily gift!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text('Collect ${perks.dailyBonusCoins} free coins today. Come back every day for more.',
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.monetization_on, color: kCoin),
                    label: Text('Collect +${perks.dailyBonusCoins} coins'),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      );
      if (claim == true && mounted) {
        await s.api.claimDailyBonus();
        await s.refresh();
        if (mounted) showInfo(context, '+${perks.dailyBonusCoins} coins added 🎉');
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _incomingPoll?.cancel();
    super.dispose();
  }

  Future<void> _checkIncoming() async {
    if (_showingCall) return;
    final me = context.read<Session>().me;
    if (me == null || !me.isApproved || !me.profileComplete) return;
    try {
      final call = await context.read<Session>().api.incomingCall();
      if (call == null || _seenCalls.contains(call.id) || !mounted) return;
      _seenCalls.add(call.id);
      _showingCall = true;
      await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => IncomingCallScreen(call: call)));
      _showingCall = false;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me!;
    final pages = <Widget>[
      if (!me.isAdmin || me.profileComplete) const DiscoverScreen(),
      if (!me.isAdmin || me.profileComplete) const SearchScreen(),
      if (!me.isAdmin || me.profileComplete) ChatsScreen(key: ValueKey(_chatsVersion)),
      if (!me.isAdmin || me.profileComplete) InterestsScreen(key: ValueKey(_interestsVersion)),
      if (me.isAdmin) const AdminScreen(),
      const MyProfileScreen(),
    ];
    final items = <NavigationDestination>[
      if (!me.isAdmin || me.profileComplete)
        const NavigationDestination(
            icon: Icon(Icons.style_outlined),
            selectedIcon: Icon(Icons.style),
            label: 'Discover'),
      if (!me.isAdmin || me.profileComplete)
        const NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
      if (!me.isAdmin || me.profileComplete)
        const NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: 'Chats'),
      if (!me.isAdmin || me.profileComplete)
        const NavigationDestination(
            icon: Icon(Icons.favorite_border),
            selectedIcon: Icon(Icons.favorite),
            label: 'Interests'),
      if (me.isAdmin)
        const NavigationDestination(
            icon: Icon(Icons.admin_panel_settings_outlined), label: 'Admin'),
      const NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'My profile'),
    ];
    final index = _index.clamp(0, pages.length - 1);
    return Scaffold(
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() {
          if (items[i].label == 'Chats' && _index != i) _chatsVersion++;
          if (items[i].label == 'Interests' && _index != i) _interestsVersion++;
          _index = i;
        }),
        destinations: items,
      ),
    );
  }
}
