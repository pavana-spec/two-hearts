import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'fx.dart';

/// A blurred "who could it be?" card for hidden likes and Top Picks.
class MysteryCard extends StatelessWidget {
  final String initial;
  final String? subtitle;
  final Widget? badge;
  final String action;
  final VoidCallback onTap;
  const MysteryCard({super.key, required this.initial, this.subtitle, this.badge, required this.action, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(fit: StackFit.expand, children: [
          const DecoratedBox(decoration: BoxDecoration(gradient: kRomanceGradient)),
          const FloatingHearts(count: 6),
          // big blurred letter so it feels like a hidden photo
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Center(
              child: Text(initial, style: const TextStyle(fontSize: 120, fontWeight: FontWeight.w900, color: Colors.white)),
            ),
          ),
          Container(color: Colors.black.withValues(alpha: 0.12)),
          const Center(child: Icon(Icons.lock_rounded, color: Colors.white, size: 34)),
          if (badge != null) Positioned(top: 10, left: 10, child: badge!),
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (subtitle != null)
                Text(subtitle!, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Text(action, textAlign: TextAlign.center,
                    style: const TextStyle(color: kRose, fontWeight: FontWeight.bold, fontSize: 13)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Gold "Super Like" pill.
class SuperLikeBadge extends StatelessWidget {
  final String text;
  const SuperLikeBadge({super.key, this.text = 'Super Like'});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.star_rounded, color: Colors.white, size: 15),
          const SizedBox(width: 3),
          Text(text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
        ]),
      );
}
