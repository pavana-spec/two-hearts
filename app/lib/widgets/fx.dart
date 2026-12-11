import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Soft rose → coral → peach background used on the special screens.
const kRomanceGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color(0xFFD6305C),
    Color(0xFFEF5A7A),
    Color(0xFFFF8A65),
    Color(0xFFFFB199)
  ],
  stops: [0, 0.35, 0.75, 1],
);

/// Gradient background with hearts slowly floating up.
class RomanticBackground extends StatelessWidget {
  final Widget child;
  final int hearts;
  const RomanticBackground({super.key, required this.child, this.hearts = 18});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: kRomanceGradient),
      child: Stack(children: [
        Positioned.fill(child: FloatingHearts(count: hearts)),
        Positioned.fill(child: child),
      ]),
    );
  }
}

/// Hearts drifting upwards and swaying, drawn in one painter (cheap to animate).
class FloatingHearts extends StatefulWidget {
  final int count;
  final Color color;
  const FloatingHearts({super.key, this.count = 18, this.color = Colors.white});

  @override
  State<FloatingHearts> createState() => _FloatingHeartsState();
}

class _FloatingHeartsState extends State<FloatingHearts>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 14))
        ..repeat();
  late final List<_HeartSeed> _seeds;

  @override
  void initState() {
    super.initState();
    final r = math.Random(7);
    _seeds = List.generate(
      widget.count,
      (_) => _HeartSeed(
        x: r.nextDouble(),
        size: 10 + r.nextDouble() * 22,
        speed: 0.5 + r.nextDouble() * 0.9,
        phase: r.nextDouble(),
        sway: 8 + r.nextDouble() * 22,
        opacity: 0.10 + r.nextDouble() * 0.25,
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(
              painter: _HeartsPainter(_seeds, _c.value, widget.color)),
        ),
      ),
    );
  }
}

class _HeartSeed {
  final double x, size, speed, phase, sway, opacity;
  _HeartSeed(
      {required this.x,
      required this.size,
      required this.speed,
      required this.phase,
      required this.sway,
      required this.opacity});
}

class _HeartsPainter extends CustomPainter {
  final List<_HeartSeed> seeds;
  final double t;
  final Color color;
  _HeartsPainter(this.seeds, this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in seeds) {
      final p = (t * s.speed + s.phase) % 1.0; // 0 → 1 bottom to top
      final y = size.height * (1.1 - p * 1.25);
      final x =
          size.width * s.x + math.sin((p + s.phase) * math.pi * 4) * s.sway;
      final fade = p < 0.1 ? p / 0.1 : (p > 0.85 ? (1 - p) / 0.15 : 1.0);
      final paint = Paint()
        ..color = color.withValues(alpha: s.opacity * fade.clamp(0.0, 1.0));
      canvas.drawPath(heartPath(Offset(x, y), s.size), paint);
    }
  }

  @override
  bool shouldRepaint(_HeartsPainter old) => old.t != t;
}

/// A heart shape centred on [c], [size] wide.
Path heartPath(Offset c, double size) {
  final w = size, h = size * 0.9;
  final x = c.dx - w / 2, y = c.dy - h / 2;
  return Path()
    ..moveTo(x + w / 2, y + h * 0.28)
    ..cubicTo(x + w * 0.15, y - h * 0.15, x - w * 0.35, y + h * 0.45, x + w / 2,
        y + h)
    ..moveTo(x + w / 2, y + h * 0.28)
    ..cubicTo(x + w * 0.85, y - h * 0.15, x + w * 1.35, y + h * 0.45, x + w / 2,
        y + h);
}

/// Frosted white card for use on top of the gradient.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const GlassCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF8E1238).withValues(alpha: 0.25),
              blurRadius: 30,
              offset: const Offset(0, 14))
        ],
      ),
      child: child,
    );
  }
}

/// Heart that gently beats.
class PulsingHeart extends StatefulWidget {
  final double size;
  final Color color;
  const PulsingHeart({super.key, this.size = 48, this.color = kRose});

  @override
  State<PulsingHeart> createState() => _PulsingHeartState();
}

class _PulsingHeartState extends State<PulsingHeart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: Tween(begin: 0.88, end: 1.1)
            .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
        child: Icon(Icons.favorite, size: widget.size, color: widget.color),
      );
}

/// One-shot burst of confetti and little hearts. Plays when it appears (or when [play] changes to true).
class ConfettiBurst extends StatefulWidget {
  final bool play;
  final int pieces;
  const ConfettiBurst({super.key, this.play = true, this.pieces = 90});

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2600));
  late List<_Piece> _pieces;

  static const _colors = [
    kRose,
    kCoral,
    Color(0xFFFFD54F),
    Color(0xFFF48FB1),
    Colors.white,
    Color(0xFFBA68C8)
  ];

  @override
  void initState() {
    super.initState();
    _seed();
    if (widget.play) _c.forward();
  }

  void _seed() {
    final r = math.Random();
    _pieces = List.generate(widget.pieces, (i) {
      final angle = -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.3;
      final speed = 0.55 + r.nextDouble() * 0.75;
      return _Piece(
        vx: math.cos(angle) * speed,
        vy: math.sin(angle) * speed,
        spin: (r.nextDouble() - 0.5) * 14,
        size: 5 + r.nextDouble() * 7,
        color: _colors[i % _colors.length],
        heart: r.nextDouble() < 0.25,
      );
    });
  }

  @override
  void didUpdateWidget(ConfettiBurst old) {
    super.didUpdateWidget(old);
    if (widget.play && !old.play) {
      _seed();
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => _c.value == 0
            ? const SizedBox.expand()
            : CustomPaint(
                size: Size.infinite,
                painter: _ConfettiPainter(_pieces, _c.value)),
      ),
    );
  }
}

class _Piece {
  final double vx, vy, spin, size;
  final Color color;
  final bool heart;
  _Piece(
      {required this.vx,
      required this.vy,
      required this.spin,
      required this.size,
      required this.color,
      required this.heart});
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double t;
  _ConfettiPainter(this.pieces, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height * 0.42);
    final scale = size.shortestSide * 0.9;
    for (final p in pieces) {
      final x = origin.dx + p.vx * t * scale;
      final y = origin.dy + p.vy * t * scale + 0.9 * t * t * scale; // gravity
      final fade = t > 0.7 ? (1 - t) / 0.3 : 1.0;
      final paint = Paint()
        ..color = p.color.withValues(alpha: fade.clamp(0.0, 1.0));
      if (p.heart) {
        canvas.drawPath(heartPath(Offset(x, y), p.size * 1.6), paint);
      } else {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(p.spin * t);
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(
                    center: Offset.zero, width: p.size, height: p.size * 0.55),
                const Radius.circular(1.5)),
            paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// Vibe match ring: the percentage counts up while a gradient arc fills,
/// two hearts glide together, and confetti pops for a strong match (75%+).
/// A null [percent] shows a locked ring.
class AnimatedMatchRing extends StatefulWidget {
  final int? percent;
  final double size;
  const AnimatedMatchRing({super.key, required this.percent, this.size = 96});

  @override
  State<AnimatedMatchRing> createState() => _AnimatedMatchRingState();
}

class _AnimatedMatchRingState extends State<AnimatedMatchRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800));
  late final Animation<double> _fill =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  bool _burst = false;

  @override
  void initState() {
    super.initState();
    if (widget.percent != null) _start();
  }

  void _start() {
    _c.forward(from: 0).then((_) {
      if (mounted && (widget.percent ?? 0) >= 75) setState(() => _burst = true);
    });
  }

  @override
  void didUpdateWidget(AnimatedMatchRing old) {
    super.didUpdateWidget(old);
    if (widget.percent != null && old.percent != widget.percent) {
      _burst = false;
      _start();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    if (widget.percent == null) {
      return SizedBox(
        width: s,
        height: s,
        child: CustomPaint(
          painter: _RingPainter(0.65, locked: true),
          child: Center(
              child: Icon(Icons.lock_rounded,
                  color: kRose.withValues(alpha: 0.7), size: s * 0.3)),
        ),
      );
    }
    final target = widget.percent!;
    return SizedBox(
      width: s,
      height: s,
      child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: _fill,
              builder: (_, __) {
                final v = _fill.value;
                final shown = (target * v).round();
                final gap = (1 - v) * s * 0.22; // hearts start apart and meet
                return CustomPaint(
                  size: Size(s, s),
                  painter: _RingPainter(target / 100 * v),
                  child: SizedBox(
                    width: s,
                    height: s,
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: s * 0.24,
                            child:
                                Stack(alignment: Alignment.center, children: [
                              Transform.translate(
                                offset: Offset(-s * 0.07 - gap, 0),
                                child: Icon(Icons.favorite,
                                    size: s * 0.22, color: kRose),
                              ),
                              Transform.translate(
                                offset: Offset(s * 0.07 + gap, 0),
                                child: Icon(Icons.favorite,
                                    size: s * 0.22, color: kCoral),
                              ),
                            ]),
                          ),
                          Text('$shown%',
                              style: TextStyle(
                                  fontSize: s * 0.22,
                                  fontWeight: FontWeight.w800,
                                  color: kRose,
                                  height: 1.1)),
                        ]),
                  ),
                );
              },
            ),
            if (_burst)
              Positioned(
                left: -s,
                top: -s,
                width: s * 3,
                height: s * 3,
                child: const ConfettiBurst(pieces: 50),
              ),
          ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value; // 0..1
  final bool locked;
  _RingPainter(this.value, {this.locked = false});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.085;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = kRose.withValues(alpha: 0.10));
    if (value <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    if (locked) {
      paint.color = kRose.withValues(alpha: 0.22);
    } else {
      paint.shader = const SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [kCoral, kRose, Color(0xFFB0124A)],
        transform: GradientRotation(-math.pi / 2),
      ).createShader(rect);
    }
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.locked != locked;
}

/// "Verified work email" badge, e.g. ✓ Works at infosys.com
class WorkBadge extends StatelessWidget {
  final String domain;
  final bool light;
  const WorkBadge({super.key, required this.domain, this.light = true});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: light ? Colors.white : const Color(0xFFE8F5E9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.verified_rounded, size: 16, color: Color(0xFF2E7D32)),
          const SizedBox(width: 4),
          Text('Works at $domain',
              style: const TextStyle(color: Color(0xFF2E7D32), fontWeight: FontWeight.bold, fontSize: 12)),
        ]),
      );
}

/// Gold used for Premium and Super Like.
const kGold = Color(0xFFF5B301);
const kGoldGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFFFD86B), Color(0xFFF5B301), Color(0xFFE08E00)],
);

/// Small gold "PREMIUM" pill.
class PremiumBadge extends StatelessWidget {
  const PremiumBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(10)),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.workspace_premium_rounded, size: 14, color: Colors.white),
          SizedBox(width: 3),
          Text('PREMIUM', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
        ]),
      );
}

/// Blue ✓ shown next to names of selfie-verified members.
class VerifiedBadge extends StatelessWidget {
  final double size;
  const VerifiedBadge({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Photo verified',
        child: Container(
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: Icon(Icons.verified_rounded, size: size, color: const Color(0xFF1D9BF0)),
        ),
      );
}

/// Lock overlay for private (blurred) photos.
class PrivatePhotoNote extends StatelessWidget {
  final String text;
  const PrivatePhotoNote({super.key, this.text = 'Photos visible after you match'});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_rounded, color: Colors.white, size: 16),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
        ]),
      );
}
