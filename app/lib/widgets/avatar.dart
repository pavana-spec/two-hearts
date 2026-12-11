import 'package:flutter/material.dart';

import '../theme.dart';

class Avatar extends StatelessWidget {
  final String? url;
  final String name;
  final double radius;
  const Avatar(
      {super.key, required this.url, required this.name, this.radius = 28});

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((w) => w.isEmpty ? '' : w[0].toUpperCase())
        .join();
    return CircleAvatar(
      radius: radius,
      backgroundColor: kCoral.withValues(alpha: 0.25),
      foregroundImage: url != null ? NetworkImage(url!) : null,
      child: Text(initials,
          style: TextStyle(
              fontSize: radius * 0.6,
              color: kRose,
              fontWeight: FontWeight.bold)),
    );
  }
}
