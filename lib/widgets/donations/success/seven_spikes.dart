import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The picture on the donation-success screen: a seed that grows seven spikes, a hundred grains in
/// each (Al-Baqarah 2:261, the verse the screen already carries). Drawn, not animated from a file,
/// so it can grow, catch light and sway.
///
/// The geometry and the timeline are the Figma storyboard's ("Donation success redesign" page of the
/// app file), number for number: the plant is laid out in a 320 x 300 box with the soil at y = 262.
///
/// One clock drives the growth: [SevenSpikesPainter.intro] (0..1 over [SevenSpikesTimeline.total]).
/// A second, slow one ([SevenSpikesPainter.ambient], 0..1, repeating) is only the sway and the
/// twinkle once it is standing, so a finished picture is a pure function of two numbers.
abstract final class SevenSpikesTimeline {
  /// Seconds the whole screen's entrance takes (the plant itself is done by about 3.6 s).
  static const double total = 4.4;

  static const double seedLands = 0.55;
  static const double trunkStart = 0.60;
  static const double trunkDuration = 0.70;

  static const double stemFirst = 1.20;
  static const double stemGap = 0.11;
  static const double stemDuration = 0.55;

  /// A stem's ear starts filling this long after the stem starts drawing.
  static const double earDelay = 0.35;
  static const double grainGap = 0.045;
  static const double grainDuration = 0.28;

  static const double lightStart = 2.80;
  static const double lightDuration = 0.80;

  /// Seconds at which each of the seven stems begins (for haptics).
  static double stemStartAt(int j) => stemFirst + j * stemGap;

  static const int stemCount = 7;
  static const int grainsPerEar = 15;
  static int get grainCount => stemCount * grainsPerEar;
}

class _Grain {
  final Offset center;
  final Offset dir;
  final double halfLength;
  final double halfWidth;

  /// 0..6 for a pair, 7 for the tip: when it pops within its ear.
  final int index;
  final bool bright;
  final int global;

  const _Grain(this.center, this.dir, this.halfLength, this.halfWidth, this.index, this.bright, this.global);
}

class _Stem {
  final int order;
  final Offset control;
  final Offset end;
  final Offset tangent;
  final double earLength;
  final double start;
  final List<_Grain> grains;

  const _Stem(this.order, this.control, this.end, this.tangent, this.earLength, this.start, this.grains);
}

/// Static layout, computed once.
class SevenSpikesGeometry {
  SevenSpikesGeometry._();

  static final SevenSpikesGeometry instance = SevenSpikesGeometry._().._build();

  static const Offset ground = Offset(160, 262);
  static const Offset node = Offset(160, 176);
  static const List<Offset> trunk = [Offset(160, 262), Offset(156, 236), Offset(164, 206), Offset(160, 176)];
  static const List<int> _order = [0, 1, -1, 2, -2, 3, -3];

  late final List<_Stem> _stems;

  static Offset _dir(double degrees) {
    final r = degrees * math.pi / 180;
    return Offset(math.sin(r), -math.cos(r));
  }

  static Offset _rotate(Offset v, double degrees) {
    final r = degrees * math.pi / 180;
    final c = math.cos(r), s = math.sin(r);
    return Offset(v.dx * c - v.dy * s, v.dx * s + v.dy * c);
  }

  void _build() {
    var global = 0;
    final out = <_Stem>[];
    for (var j = 0; j < _order.length; j++) {
      final i = _order[j];
      final theta = i * 15.5;
      final length = 96.0 - i.abs() * 7;
      final phi = theta + (i == 0 ? 0 : i.sign) * 8.0;
      final c = node + _dir(theta) * (length * 0.6);
      final e = node + _dir(phi) * length;
      final t = e - c;
      final tangent = t / t.distance;
      final earLength = 48.0 - i.abs() * 2.5;
      final normal = Offset(-tangent.dy, tangent.dx);
      final grains = <_Grain>[];
      for (var k = 0; k < 7; k++) {
        final u = (k + 0.6) / 7.6 * earLength;
        for (final side in const [-1.0, 1.0]) {
          final center = e + tangent * (u + 2) + normal * (side * 3.0);
          grains.add(_Grain(center, _rotate(tangent, side * 30), 5.6, 2.6, k, k / 7 > 0.5, global++));
        }
      }
      grains.add(_Grain(e + tangent * (earLength + 2), tangent, 6, 2.8, 7, true, global++));
      out.add(_Stem(i, c, e, tangent, earLength, SevenSpikesTimeline.stemStartAt(j), grains));
    }
    _stems = out;
  }
}

class SevenSpikesPainter extends CustomPainter {
  SevenSpikesPainter({required this.intro, required this.ambient}) : super(repaint: Listenable.merge([intro, ambient]));

  /// 0..1 across [SevenSpikesTimeline.total].
  final Animation<double> intro;

  /// 0..1, repeating; only read once the plant is standing.
  final Animation<double> ambient;

  static const Color gold = Color(0xFFC4962A);
  static const Color goldHi = Color(0xFFE8C468);
  static const Color goldDeep = Color(0xFFB88A22);
  static const Color hot = Color(0xFFFFF1C2);

  // The part of the 320 x 300 layout the plant actually occupies.
  static const double _vx = 40, _vy = 14, _vw = 240, _vh = 258;

  static double _clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double _outCubic(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double _inCubic(double x) => x * x * x;
  static double _outBack(double x) {
    const c1 = 1.70158, c3 = c1 + 1;
    return 1 + c3 * math.pow(x - 1, 3) + c1 * math.pow(x - 1, 2);
  }

  static Offset _cubic(List<Offset> p, double t) {
    final u = 1 - t;
    return p[0] * (u * u * u) + p[1] * (3 * u * u * t) + p[2] * (3 * u * t * t) + p[3] * (t * t * t);
  }

  static Offset _quad(Offset a, Offset c, Offset b, double t) {
    final u = 1 - t;
    return a * (u * u) + c * (2 * u * t) + b * (t * t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / _vw, size.height / _vh);
    final geo = SevenSpikesGeometry.instance;
    final t = intro.value.clamp(0.0, 1.0) * SevenSpikesTimeline.total;
    final amb = ambient.value;
    final settle = _clamp01((t - 3.0) / 0.6);

    canvas.save();
    canvas.translate((size.width - _vw * scale) / 2 - _vx * scale, (size.height - _vh * scale) / 2 - _vy * scale);
    canvas.scale(scale);

    _paintGlowAndSoil(canvas, t);
    _paintSeed(canvas, t);

    // Trunk.
    final tp = _outCubic(_clamp01((t - SevenSpikesTimeline.trunkStart) / SevenSpikesTimeline.trunkDuration));
    if (tp > 0) {
      final path = Path()..moveTo(SevenSpikesGeometry.trunk[0].dx, SevenSpikesGeometry.trunk[0].dy);
      for (var s = 1; s <= 20; s++) {
        final p = _cubic(SevenSpikesGeometry.trunk, tp * s / 20);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, _stroke(3, _lit(goldDeep, SevenSpikesGeometry.ground + const Offset(0, -40), t)));
    }

    // Stems and ears.
    final twinkleSlot = (amb * 8).floor();
    final twinkleFrac = amb * 8 - twinkleSlot;
    final twinkleGrain = (twinkleSlot * 37 + 11) % SevenSpikesTimeline.grainCount;
    final twinkle = settle > 0 ? math.sin(math.pi * twinkleFrac) * settle : 0.0;

    for (var j = 0; j < geo._stems.length; j++) {
      final st = geo._stems[j];
      final sp = _outCubic(_clamp01((t - st.start) / SevenSpikesTimeline.stemDuration));
      if (sp <= 0) continue;
      final sway = settle * 1.5 * math.sin(2 * math.pi * amb + j * 0.9) * math.pi / 180;
      canvas.save();
      if (sway != 0) {
        canvas.translate(SevenSpikesGeometry.node.dx, SevenSpikesGeometry.node.dy);
        canvas.rotate(sway);
        canvas.translate(-SevenSpikesGeometry.node.dx, -SevenSpikesGeometry.node.dy);
      }
      final stem = Path()..moveTo(SevenSpikesGeometry.node.dx, SevenSpikesGeometry.node.dy);
      for (var s = 1; s <= 18; s++) {
        final p = _quad(SevenSpikesGeometry.node, st.control, st.end, sp * s / 18);
        stem.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        stem,
        _stroke(2.2, _lit(goldDeep, _quad(SevenSpikesGeometry.node, st.control, st.end, sp * 0.5), t)),
      );

      final earStart = st.start + SevenSpikesTimeline.earDelay;
      for (final g in st.grains) {
        final pop = _outBack(
          _clamp01((t - (earStart + g.index * SevenSpikesTimeline.grainGap)) / SevenSpikesTimeline.grainDuration),
        );
        if (pop <= 0) continue;
        final tw = g.global == twinkleGrain ? twinkle : 0.0;
        final sc = math.max(0.001, pop) * (1 + 0.35 * tw);
        final base = g.center - g.dir * g.halfLength;
        final c = base + (g.center - base) * sc;
        var color = g.bright ? goldHi : gold;
        color = _lit(color, g.center, t);
        if (tw > 0) color = Color.lerp(color, hot, tw * 0.8)!;
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(math.atan2(g.dir.dy, g.dir.dx));
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 2 * g.halfLength * sc, height: 2 * g.halfWidth * sc),
          Paint()..color = color.withValues(alpha: 0.95),
        );
        canvas.restore();
      }
      final tipDone = _clamp01((t - (earStart + 7 * SevenSpikesTimeline.grainGap + 0.1)) / 0.2);
      if (tipDone > 0) {
        final tip = st.end + st.tangent * (st.earLength + 8);
        final end = tip + st.tangent * (14 * tipDone);
        canvas.drawLine(tip, end, _stroke(1, goldHi.withValues(alpha: 0.8)));
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _paintGlowAndSoil(Canvas canvas, double t) {
    final glowA = _clamp01((t - 0.55) / 1.2) * (0.85 + 0.15 * _clamp01((t - 2.8) / 0.8));
    if (glowA > 0) {
      const c = Offset(160, 170);
      canvas.drawCircle(
        c,
        150,
        Paint()
          // Additive, so it warms the blue instead of greying it.
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFB07A1E).withValues(alpha: 0.2 * glowA),
              gold.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: 150)),
      );
    }
    const soil = Rect.fromLTWH(50, 261.25, 220, 1.5);
    canvas.drawRect(
      soil,
      Paint()
        ..shader = LinearGradient(
          colors: [gold.withValues(alpha: 0), goldHi.withValues(alpha: 0.9), gold.withValues(alpha: 0)],
        ).createShader(soil),
    );
    if (t > SevenSpikesTimeline.seedLands && t < 1.4) {
      final p = _clamp01((t - SevenSpikesTimeline.seedLands) / 0.8);
      final r = 8 + 62 * _outCubic(p);
      canvas.drawOval(
        Rect.fromCenter(center: SevenSpikesGeometry.ground, width: r * 2, height: r * 2 * 0.2),
        _stroke(1.5, goldHi.withValues(alpha: 0.55 * (1 - p))),
      );
    }
  }

  void _paintSeed(Canvas canvas, double t) {
    if (t >= 1.15) return;
    final fall = _clamp01(t / SevenSpikesTimeline.seedLands);
    final y = SevenSpikesGeometry.ground.dy - 9 - 210 * (1 - _inCubic(fall));
    final fade = t < 0.6 ? 1.0 : 1 - _clamp01((t - 0.6) / 0.5);
    final angle = (-22 * _inCubic(fall) + 10 * (1 - fall) - 8) * math.pi / 180;
    canvas.save();
    canvas.translate(SevenSpikesGeometry.ground.dx, y);
    canvas.rotate(angle);
    if (t < SevenSpikesTimeline.seedLands) {
      for (var k = 3; k >= 1; k--) {
        final ty = -k * 16 * (1 - _inCubic(fall) * 0.4);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(0, ty), width: 6, height: 16),
          Paint()..color = goldHi.withValues(alpha: 0.12 * (4 - k) / 3),
        );
      }
    }
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 12, height: 20),
      Paint()..color = goldHi.withValues(alpha: fade),
    );
    if (fade > 0.2) {
      canvas.drawLine(
        const Offset(0, -7),
        const Offset(0, 7),
        _stroke(1, const Color(0xFF8A6718).withValues(alpha: 0.7 * fade)),
      );
    }
    canvas.restore();
  }

  /// Warm light running from the soil to the tips between 2.8 and 3.6 s.
  Color _lit(Color base, Offset at, double t) {
    final pp = (t - SevenSpikesTimeline.lightStart) / SevenSpikesTimeline.lightDuration;
    if (pp < -0.15 || pp > 1.2) return base;
    final d = (SevenSpikesGeometry.ground.dy - at.dy) / (SevenSpikesGeometry.ground.dy - 18);
    final centre = -0.15 + pp * 1.35;
    final x = (d - centre) / 0.12;
    final k = math.exp(-x * x);
    return k < 0.02 ? base : Color.lerp(base, hot, 0.85 * k)!;
  }

  static Paint _stroke(double width, Color color) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;

  @override
  bool shouldRepaint(SevenSpikesPainter old) => old.intro != intro || old.ambient != ambient;
}
