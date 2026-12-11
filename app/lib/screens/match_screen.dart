import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../widgets/avatar.dart';
import '../widgets/fx.dart';
import 'chat_screen.dart';

/// Full-screen "It's a match!" shown when two people like each other.
class MatchScreen extends StatefulWidget {
  final Profile other;
  const MatchScreen({super.key, required this.other});

  static Future<void> show(BuildContext context, Profile other) =>
      Navigator.of(context).push(PageRouteBuilder(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, __, ___) => MatchScreen(other: other),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
      ));

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = context.read<Session>().me?.profile;
    final first = widget.other.fullName.split(' ').first;
    final slide = CurvedAnimation(
        parent: _c, curve: const Interval(0, 0.6, curve: Curves.easeOutBack));
    final pop = CurvedAnimation(
        parent: _c, curve: const Interval(0.45, 1, curve: Curves.elasticOut));
    final fade = CurvedAnimation(
        parent: _c, curve: const Interval(0.5, 1, curve: Curves.easeOut));

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RomanticBackground(
        hearts: 26,
        child: Stack(children: [
          const Positioned.fill(child: ConfettiBurst(pieces: 120)),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                const Spacer(),
                ScaleTransition(
                  scale: pop,
                  child: const Text("It's a match!",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 44,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        shadows: [
                          Shadow(
                              color: Color(0x55000000),
                              blurRadius: 12,
                              offset: Offset(0, 4))
                        ],
                      )),
                ),
                const SizedBox(height: 10),
                FadeTransition(
                  opacity: fade,
                  child: Text('You and $first like each other',
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(color: Colors.white, fontSize: 17)),
                ),
                const SizedBox(height: 40),
                AnimatedBuilder(
                  animation: slide,
                  builder: (_, __) {
                    final d = (1 - slide.value) * 160;
                    return SizedBox(
                      height: 150,
                      child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            Transform.translate(
                              offset: Offset(-62 - d, 0),
                              child: Transform.rotate(
                                  angle: -0.12,
                                  child: _photo(
                                      me?.photoUrl, me?.fullName ?? 'Me')),
                            ),
                            Transform.translate(
                              offset: Offset(62 + d, 0),
                              child: Transform.rotate(
                                  angle: 0.12,
                                  child: _photo(widget.other.photoUrl,
                                      widget.other.fullName)),
                            ),
                            ScaleTransition(
                              scale: pop,
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                          color: Color(0x33000000),
                                          blurRadius: 12)
                                    ]),
                                child: const PulsingHeart(size: 34),
                              ),
                            ),
                          ]),
                    );
                  },
                ),
                const Spacer(),
                FadeTransition(
                  opacity: fade,
                  child: Column(children: [
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFFD6305C)),
                        onPressed: () => Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                                builder: (_) => ChatScreen(
                                    userId: widget.other.userId, preview: widget.other))),
                        icon: const Icon(Icons.chat_bubble_rounded),
                        label: Text('Chat with $first'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Keep exploring',
                          style: TextStyle(color: Colors.white, fontSize: 16)),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _photo(String? url, String name) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: Colors.white, width: 5),
          boxShadow: const [
            BoxShadow(
                color: Color(0x44000000), blurRadius: 16, offset: Offset(0, 8))
          ],
        ),
        child: Avatar(url: url, name: name, radius: 62),
      );
}
