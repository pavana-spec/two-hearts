import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'avatar.dart';

class ProfileCard extends StatelessWidget {
  final Profile profile;
  final VoidCallback? onTap;
  final Widget? trailing;
  const ProfileCard(
      {super.key, required this.profile, this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Avatar(url: p.photoUrl, name: p.fullName, radius: 34),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.fullName,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(
                        '${p.age} yrs · ${p.caste}${p.heightCm != null ? ' · ${p.heightCm} cm' : ''}',
                        style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 6),
                    Row(children: [
                      const Icon(Icons.work_outline, size: 16, color: kRose),
                      const SizedBox(width: 4),
                      Expanded(
                          child: Text(p.occupation,
                              overflow: TextOverflow.ellipsis)),
                    ]),
                    const SizedBox(height: 2),
                    Row(children: [
                      const Icon(Icons.place_outlined, size: 16, color: kRose),
                      const SizedBox(width: 4),
                      Expanded(
                          child: Text(p.location,
                              overflow: TextOverflow.ellipsis)),
                    ]),
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else if (p.match?.available == true)
                MatchBadge(match: p.match!),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small match pill: the percentage once unlocked, or a lock before that.
class MatchBadge extends StatelessWidget {
  final MatchInfo match;
  const MatchBadge({super.key, required this.match});

  @override
  Widget build(BuildContext context) {
    if (match.unlocked && match.percent != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [kRose, kCoral]),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.favorite, color: Colors.white, size: 14),
          const SizedBox(width: 4),
          Text('${match.percent}%',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold)),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        border: Border.all(color: kRose.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.lock, color: kRose, size: 13),
        SizedBox(width: 3),
        Text('?? %',
            style: TextStyle(
                color: kRose, fontWeight: FontWeight.bold, fontSize: 13)),
      ]),
    );
  }
}
