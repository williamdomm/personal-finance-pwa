import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The ten plants a savings goal can grow into (FR-112). Picked from the goal id, so a goal
/// keeps its plant on every device without storing anything extra.
enum PlantSpecies { sunflower, tulip, rose, daisy, lavender, lotus, cherry, apple, bonsai, cactus }

PlantSpecies plantOf(String goalId) {
  var h = 0;
  for (final c in goalId.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return PlantSpecies.values[h % PlantSpecies.values.length];
}

/// A potted plant that grows with [progress] (0 = seed, 1 = in full bloom / fruit, with
/// sparkles). Growth animates when the progress changes, e.g. after a deposit.
class GoalPlant extends StatelessWidget {
  const GoalPlant({super.key, required this.species, required this.progress, this.size = 64, this.animate = true});
  final PlantSpecies species;
  final double progress;
  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final target = progress.clamp(0.0, 1.0);
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget paint(double g) => CustomPaint(size: Size.square(size), painter: _PlantPainter(species, g, dark));
    if (!animate) return paint(target);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: target),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutBack,
      builder: (_, g, _) => paint(g.clamp(0.0, 1.0)),
    );
  }
}

class _PlantPainter extends CustomPainter {
  _PlantPainter(this.species, this.g, this.dark);
  final PlantSpecies species;
  final double g;
  final bool dark;

  static const _leaf = Color(0xFF34D399), _leafDark = Color(0xFF059669), _stem = Color(0xFF10B981);
  static const _trunk = Color(0xFF8B5A2B);

  late double w;
  late Offset base; // where the plant leaves the soil

  @override
  void paint(Canvas c, Size s) {
    w = s.width;
    base = Offset(w * .5, w * .74);
    _pot(c);
    if (g <= 0.02) return _seed(c);
    if (g < 0.12) return _sprout(c, (g - 0.02) / 0.10);
    final t = (g - 0.12) / 0.88; // 0 → 1 over the rest of the journey
    switch (species) {
      case PlantSpecies.cherry || PlantSpecies.apple:
        _tree(c, t, fruit: species == PlantSpecies.apple);
      case PlantSpecies.bonsai:
        _bonsai(c, t);
      case PlantSpecies.cactus:
        _cactus(c, t);
      case PlantSpecies.lavender:
        _lavender(c, t);
      default:
        _flower(c, t);
    }
    if (g >= 1) _sparkles(c);
  }

  /* ---------- pot, seed, sprout ---------- */

  void _pot(Canvas c) {
    final top = w * .76, bottom = w * .97;
    final pot = Path()
      ..moveTo(w * .27, top)
      ..lineTo(w * .73, top)
      ..lineTo(w * .66, bottom)
      ..quadraticBezierTo(w * .5, bottom + w * .015, w * .34, bottom)
      ..close();
    c.drawPath(pot, Paint()..color = const Color(0xFFD97757));
    c.drawRRect(RRect.fromLTRBR(w * .23, top - w * .05, w * .77, top + w * .015, Radius.circular(w * .02)),
        Paint()..color = const Color(0xFFE8916E));
    c.drawOval(Rect.fromCenter(center: Offset(w * .5, top - w * .045), width: w * .46, height: w * .05),
        Paint()..color = const Color(0xFF5B3A29));
  }

  void _seed(Canvas c) {
    c.drawOval(Rect.fromCenter(center: base.translate(0, -w * .005), width: w * .1, height: w * .065),
        Paint()..color = const Color(0xFFB7791F));
  }

  void _sprout(Canvas c, double t) {
    final h = w * (.05 + .1 * t);
    final top = base.translate(0, -h);
    c.drawLine(base, top, _strokePaint(_stem, w * .025));
    _leafAt(c, top, -2.4, w * (.06 + .05 * t), _leaf);
    _leafAt(c, top, -0.75, w * (.06 + .05 * t), _leaf);
  }

  /* ---------- flowers ---------- */

  void _flower(Canvas c, double t) {
    final h = w * (.16 + .34 * t);
    final top = base.translate(0, -h);
    final stem = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(base.dx + w * .04, base.dy - h * .5, top.dx, top.dy);
    c.drawPath(stem, _strokePaint(_stem, w * .028));
    final leaves = 1 + (t * 4).floor().clamp(0, 3);
    for (var i = 0; i < leaves; i++) {
      final f = .25 + i * .2;
      final p = Offset(base.dx + w * .02 * math.sin(f * math.pi), base.dy - h * f);
      _leafAt(c, p, i.isEven ? -2.5 : -0.6, w * (.08 + .05 * t), i.isEven ? _leaf : _leafDark);
    }
    if (species == PlantSpecies.lotus) {
      _leafAt(c, base.translate(-w * .02, -w * .01), -2.9, w * .14 * (.5 + t), _leafDark);
      _leafAt(c, base.translate(w * .02, -w * .01), -0.25, w * .14 * (.5 + t), _leaf);
    }
    if (t < .45) return;
    final b = ((t - .45) / .55).clamp(0.0, 1.0); // bud → full bloom
    if (b < .35) return _bud(c, top, b);
    final r = w * (.07 + .09 * b);
    switch (species) {
      case PlantSpecies.sunflower:
        _petals(c, top, 14, r, r * .55, const Color(0xFFFBBF24));
        c.drawCircle(top, r * .5, Paint()..color = const Color(0xFF7C4A1E));
      case PlantSpecies.daisy:
        _petals(c, top, 12, r, r * .45, Colors.white);
        c.drawCircle(top, r * .38, Paint()..color = const Color(0xFFFBBF24));
      case PlantSpecies.tulip:
        final p = Paint()..color = const Color(0xFFEF4444);
        c.drawOval(Rect.fromCenter(center: top.translate(-r * .45, -r * .1), width: r * .9, height: r * 1.5), p);
        c.drawOval(Rect.fromCenter(center: top.translate(r * .45, -r * .1), width: r * .9, height: r * 1.5), p);
        c.drawOval(Rect.fromCenter(center: top.translate(0, -r * .25), width: r * .95, height: r * 1.6),
            Paint()..color = const Color(0xFFF87171));
      case PlantSpecies.rose:
        for (var i = 0; i < 4; i++) {
          c.drawCircle(top, r * (1 - i * .22), Paint()..color = Color.lerp(const Color(0xFFF472B6), const Color(0xFFBE185D), i / 3)!);
        }
        c.drawArc(Rect.fromCircle(center: top, radius: r * .45), 0, 4.2, false, _strokePaint(const Color(0xFFFBCFE8), w * .012));
      case PlantSpecies.lotus:
        for (var i = -2; i <= 2; i++) {
          c.save();
          c.translate(top.dx, top.dy + r * .3);
          c.rotate(i * .42);
          final petal = Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(-r * .45, -r * .6, 0, -r * 1.35)
            ..quadraticBezierTo(r * .45, -r * .6, 0, 0);
          c.drawPath(petal, Paint()..color = i.abs() == 2 ? const Color(0xFFF9A8D4) : const Color(0xFFF472B6));
          c.restore();
        }
      default:
        break;
    }
  }

  void _bud(Canvas c, Offset top, double b) {
    final r = w * (.035 + .05 * b / .35);
    final color = switch (species) {
      PlantSpecies.sunflower => const Color(0xFFFBBF24),
      PlantSpecies.daisy => Colors.white,
      PlantSpecies.tulip => const Color(0xFFEF4444),
      _ => const Color(0xFFF472B6),
    };
    c.drawOval(Rect.fromCenter(center: top.translate(0, -r * .4), width: r * 1.4, height: r * 2), Paint()..color = color);
    _leafAt(c, top, -2.2, r * 1.2, _leafDark);
    _leafAt(c, top, -0.9, r * 1.2, _leafDark);
  }

  void _petals(Canvas c, Offset center, int n, double r, double width, Color color) {
    final p = Paint()..color = color;
    for (var i = 0; i < n; i++) {
      c.save();
      c.translate(center.dx, center.dy);
      c.rotate(i * 2 * math.pi / n);
      c.drawOval(Rect.fromCenter(center: Offset(0, -r * .62), width: width * .7, height: r * .95), p);
      c.restore();
    }
  }

  void _lavender(Canvas c, double t) {
    final stems = 1 + (t * 3).floor().clamp(0, 2);
    for (var s = 0; s < stems; s++) {
      final dx = (s - (stems - 1) / 2) * w * .08;
      final h = w * (.2 + .3 * t) * (s == 1 ? 1 : .85);
      final top = base.translate(dx * 1.6, -h);
      c.drawLine(base.translate(dx * .3, 0), top, _strokePaint(_stem, w * .02));
      if (t > .3) {
        final buds = (6 * ((t - .3) / .7)).ceil();
        for (var i = 0; i < buds; i++) {
          final p = Offset.lerp(top, base, i * .07)!;
          c.drawOval(Rect.fromCenter(center: p.translate(i.isEven ? -w * .015 : w * .015, 0), width: w * .045, height: w * .06),
              Paint()..color = i < 2 ? const Color(0xFFC4B5FD) : const Color(0xFF8B5CF6));
        }
      }
    }
    _leafAt(c, base.translate(0, -w * .04), -2.6, w * .1, _leafDark);
    _leafAt(c, base.translate(0, -w * .04), -0.5, w * .1, _leaf);
  }

  /* ---------- trees & co ---------- */

  void _tree(Canvas c, double t, {required bool fruit}) {
    final h = w * (.14 + .22 * t);
    final top = base.translate(0, -h);
    c.drawLine(base, top, _strokePaint(_trunk, w * (.03 + .03 * t)));
    c.drawLine(Offset.lerp(base, top, .6)!, top.translate(-w * .08 * t, -w * .02), _strokePaint(_trunk, w * .02));
    c.drawLine(Offset.lerp(base, top, .7)!, top.translate(w * .09 * t, -w * .01), _strokePaint(_trunk, w * .02));
    final r = w * (.09 + .15 * t);
    final canopy = fruit ? const [Color(0xFF16A34A), Color(0xFF22C55E), Color(0xFF4ADE80)] : const [Color(0xFFF9A8D4), Color(0xFFF472B6), Color(0xFFFBCFE8)];
    final blobs = [Offset(0, -r * .55), Offset(-r * .7, -r * .15), Offset(r * .7, -r * .15), Offset(-r * .35, -r * .9), Offset(r * .4, -r * .85)];
    for (final (i, o) in blobs.indexed) {
      c.drawCircle(top + o, r * (i == 0 ? .75 : .55), Paint()..color = canopy[i % canopy.length]);
    }
    if (t < .55) return;
    final n = (8 * ((t - .55) / .45)).ceil();
    final rnd = math.Random(species.index * 97);
    for (var i = 0; i < n; i++) {
      final a = rnd.nextDouble() * math.pi * 2, d = rnd.nextDouble() * r * .85;
      final p = top + Offset(math.cos(a) * d, -r * .45 + math.sin(a) * d * .7);
      if (fruit) {
        c.drawCircle(p, w * .028, Paint()..color = const Color(0xFFEF4444));
      } else {
        _petals(c, p, 5, w * .035, w * .03, Colors.white);
        c.drawCircle(p, w * .01, Paint()..color = const Color(0xFFBE185D));
      }
    }
  }

  void _bonsai(Canvas c, double t) {
    final h = w * (.1 + .12 * t);
    final top = base.translate(w * .02, -h);
    final trunk = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(base.dx - w * .07, base.dy - h * .5, top.dx, top.dy);
    c.drawPath(trunk, _strokePaint(_trunk, w * (.03 + .02 * t)));
    final tiers = 1 + (t * 3).floor().clamp(0, 2);
    for (var i = 0; i < tiers; i++) {
      final cy = top.dy - i * w * .085;
      final half = w * (.2 - i * .045) * (.6 + .4 * t);
      final tri = Path()
        ..moveTo(top.dx - half, cy + w * .02)
        ..quadraticBezierTo(top.dx, cy - w * .11, top.dx + half, cy + w * .02)
        ..close();
      c.drawPath(tri, Paint()..color = i.isEven ? const Color(0xFF15803D) : const Color(0xFF22C55E));
    }
  }

  void _cactus(Canvas c, double t) {
    final h = w * (.14 + .3 * t);
    final bw = w * .14;
    final body = RRect.fromLTRBR(base.dx - bw / 2, base.dy - h, base.dx + bw / 2, base.dy + w * .01, Radius.circular(bw / 2));
    final green = Paint()..color = const Color(0xFF16A34A);
    c.drawRRect(body, green);
    c.drawLine(Offset(base.dx, base.dy - h + bw * .4), base, _strokePaint(const Color(0xFF15803D), w * .01));
    if (t > .35) {
      final a = ((t - .35) / .65).clamp(0.0, 1.0);
      final arm = Paint()..color = const Color(0xFF22C55E);
      c.drawRRect(RRect.fromLTRBR(base.dx - bw * 1.35, base.dy - h * .62 - w * .1 * a, base.dx - bw * .85, base.dy - h * .38, Radius.circular(bw)), arm);
      c.drawRRect(RRect.fromLTRBR(base.dx - bw * 1.35, base.dy - h * .44, base.dx - bw * .4, base.dy - h * .36, Radius.circular(bw)), arm);
      if (t > .55) {
        c.drawRRect(RRect.fromLTRBR(base.dx + bw * .85, base.dy - h * .8 - w * .06 * a, base.dx + bw * 1.35, base.dy - h * .55, Radius.circular(bw)), arm);
        c.drawRRect(RRect.fromLTRBR(base.dx + bw * .4, base.dy - h * .62, base.dx + bw * 1.35, base.dy - h * .54, Radius.circular(bw)), arm);
      }
    }
    if (t > .8) {
      final top = Offset(base.dx, base.dy - h);
      _petals(c, top, 6, w * .06, w * .05, const Color(0xFFF472B6));
      c.drawCircle(top, w * .02, Paint()..color = const Color(0xFFFBBF24));
    }
  }

  /* ---------- helpers ---------- */

  void _leafAt(Canvas c, Offset at, double angle, double len, Color color) {
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(angle);
    final leaf = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(len * .5, -len * .38, len, 0)
      ..quadraticBezierTo(len * .5, len * .38, 0, 0);
    c.drawPath(leaf, Paint()..color = color);
    c.restore();
  }

  void _sparkles(Canvas c) {
    final p = Paint()..color = dark ? const Color(0xFFFDE68A) : const Color(0xFFF59E0B);
    for (final (o, s) in [(Offset(w * .18, w * .2), .035), (Offset(w * .82, w * .16), .028), (Offset(w * .86, w * .46), .022)]) {
      final r = w * s;
      final star = Path()
        ..moveTo(o.dx, o.dy - r)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + r, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r)
        ..quadraticBezierTo(o.dx, o.dy, o.dx - r, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r);
      c.drawPath(star, p);
    }
  }

  Paint _strokePaint(Color color, double width) => Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  @override
  bool shouldRepaint(_PlantPainter old) => old.g != g || old.species != species || old.dark != dark;
}
