import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'trial_started_clock.dart';

/// The connect-a-bank arch, built up layer by layer as the subscribe → connect
/// transition lands on it: the root arrives at the finial, the gold trims are
/// traced from the apex down both sides, the sill spreads from the centre, the
/// cream fills in, and the bank, the thread, the lock, the ledger and its tick
/// come in one after another.
///
/// The same picture as `connect.svg`, split by `connect_layers()` in
/// `tool/generate_onboarding_illustrations.py` (`connect_<layer>.svg`, same
/// 600×720 canvas). The trims are not among the files: they are drawn here
/// from the generator's own arch geometry ([halfArch]), as open paths from the
/// apex, so they can be traced. Fills its box exactly — put it where
/// `IllustrationCanvas` puts the art.
///
/// With [clock] null it is the finished picture, still.
class ConnectArch extends StatelessWidget {
  const ConnectArch({super.key, this.clock, this.rootMarkerKey});

  final TrialStartedClock? clock;

  /// Put on an empty box at [rootMeets], so the transition can find where the
  /// root it draws has to arrive.
  final Key? rootMarkerKey;

  static const Size canvas = Size(600, 720);

  /// Where the tree's root arrives: the foot of the finial, on the apex of the
  /// outer trim.
  static const Offset rootMeets = Offset(300, 56);

  /// Back to front. The trims are drawn between `tick` and `studs`.
  static const List<String> layers = [
    'halo',
    'floaters',
    'interior',
    'bank',
    'thread',
    'lock',
    'ledger',
    'tick',
    'studs',
    'finial',
    'sill',
  ];

  static String asset(String layer) =>
      'assets/illustrations/onboarding/connect_$layer.svg';

  // The generator's arch frame (AX0, AX1, ATOP, ASPRING, ABOT).
  static const double _ax0 = 92, _ax1 = 508, _atop = 92;
  static const double _spring = 300, _bottom = 690;

  /// One side of a pointed arch, from its apex down to the foot of the jamb —
  /// the generator's `arch_path` cut in two at the apex.
  static Path halfArch({
    required double x0,
    required double x1,
    required double top,
    required bool left,
    double spring = _spring,
    double bottom = _bottom,
  }) {
    const k = 0.56, adx = 0.165, ady = 0.07;
    final w = x1 - x0, cx = (x0 + x1) / 2;
    final c1y = spring - k * (spring - top);
    final c2x = cx - w * adx, c2y = top + w * ady;
    final path = Path()..moveTo(cx, top);
    if (left) {
      path
        ..cubicTo(c2x, c2y, x0, c1y, x0, spring)
        ..lineTo(x0, bottom);
    } else {
      path
        ..cubicTo(2 * cx - c2x, c2y, x1, c1y, x1, spring)
        ..lineTo(x1, bottom);
    }
    return path;
  }

  @override
  Widget build(BuildContext context) {
    final c = clock;
    return LayoutBuilder(
      builder: (context, box) {
        final s = box.maxWidth / canvas.width;
        Alignment at(Offset p) => Alignment(
          p.dx / canvas.width * 2 - 1,
          p.dy / canvas.height * 2 - 1,
        );

        Widget layer(String name) => RepaintBoundary(
          child: SvgPicture.asset(
            asset(name),
            fit: BoxFit.fill,
            excludeFromSemantics: true,
          ),
        );

        // Timings are the storyboard's (TrialStartedClock).
        double p(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
            c == null ? 1 : c.phase(a, b, curve);

        // Every layer fills the box; only its opacity and transform change.
        Widget fade(Widget child, double o) => Positioned.fill(
          child: o >= 1 ? child : Opacity(opacity: o, child: child),
        );

        Widget build(BuildContext context, Widget? _) {
          final bank = p(5.4, 5.85);
          final floaters = p(5.4, 6.0);
          final ledger = p(5.85, 6.3);
          final lock = p(5.75, 6.2, Curves.easeOutBack);
          final tick = p(6.25, 6.6, Curves.easeOutBack);
          final sill = p(4.95, 5.4, Curves.easeInOutCubic);
          return Stack(
            children: [
              fade(layer('halo'), p(4.7, 5.8, Curves.easeInOutCubic)),
              fade(
                Transform.translate(
                  offset: Offset(0, 12 * s * (1 - floaters)),
                  child: layer('floaters'),
                ),
                floaters,
              ),
              fade(layer('interior'), p(5.15, 5.8, Curves.easeInCubic)),
              fade(
                Transform.translate(
                  offset: Offset(0, -24 * s * (1 - bank)),
                  child: layer('bank'),
                ),
                bank,
              ),
              fade(layer('thread'), p(5.65, 6.0)),
              fade(
                Transform.scale(
                  scale: 0.6 + 0.4 * lock,
                  alignment: at(const Offset(300, 410)),
                  child: layer('lock'),
                ),
                p(5.75, 6.0),
              ),
              fade(
                Transform.translate(
                  offset: Offset(0, 28 * s * (1 - ledger)),
                  child: layer('ledger'),
                ),
                ledger,
              ),
              fade(
                Transform.scale(
                  scale: 0.4 + 0.6 * tick,
                  alignment: at(const Offset(446, 480)),
                  child: layer('tick'),
                ),
                p(6.25, 6.45),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _TrimsPainter(
                    main: p(4.65, 5.45, Curves.easeInOutCubic),
                    outer: p(4.75, 5.55, Curves.easeInOutCubic),
                    inner: p(4.8, 5.6, Curves.easeInOutCubic),
                  ),
                ),
              ),
              fade(layer('studs'), p(5.2, 5.45)),
              fade(layer('finial'), p(4.55, 4.85)),
              fade(
                Transform.scale(
                  scaleX: 0.04 + 0.96 * sill,
                  alignment: at(const Offset(300, 696)),
                  child: layer('sill'),
                ),
                p(4.95, 5.1),
              ),
              Positioned(
                left: rootMeets.dx * s,
                top: rootMeets.dy * s,
                child: SizedBox.shrink(key: rootMarkerKey),
              ),
            ],
          );
        }

        return Semantics(
          image: true,
          label: 'A bank joined to Nafia through a gold lock.',
          child: c == null
              ? build(context, null)
              : AnimatedBuilder(animation: c.animation, builder: build),
        );
      },
    );
  }
}

/// The arch's three gold trims, each traced from the apex down both sides to
/// [main] / [outer] / [inner] of its length — the generator's `frame_front`
/// strokes (widths, gold gradient and the outer trim's .38 opacity included).
class _TrimsPainter extends CustomPainter {
  _TrimsPainter({required this.main, required this.outer, required this.inner});

  final double main, outer, inner;

  static const _ax0 = ConnectArch._ax0, _ax1 = ConnectArch._ax1;
  static const _top = ConnectArch._atop;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / ConnectArch.canvas.width;
    canvas.save();
    canvas.scale(s);
    final gold = ui.Gradient.linear(
      Offset.zero,
      const Offset(600, 720),
      const [Color(0xFFE3B655), Color(0xFFC4962A), Color(0xFFA87C1E)],
      const [0, 0.5, 1],
    );
    Paint stroke(double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    _trace(
      canvas,
      _ax0 - 14,
      _ax1 + 14,
      _top - 22,
      main,
      stroke(3)..shader = gold,
    );
    _trace(
      canvas,
      _ax0 - 26,
      _ax1 + 26,
      _top - 38,
      outer,
      stroke(1.2)..color = const Color(0xFFE3B655).withValues(alpha: 0.38),
    );
    _trace(canvas, _ax0, _ax1, _top, inner, stroke(1.6)..shader = gold);
    canvas.restore();
  }

  void _trace(
    Canvas canvas,
    double x0,
    double x1,
    double top,
    double progress,
    Paint paint,
  ) {
    if (progress <= 0) return;
    for (final left in const [true, false]) {
      final path = ConnectArch.halfArch(x0: x0, x1: x1, top: top, left: left);
      if (progress >= 1) {
        canvas.drawPath(path, paint);
        continue;
      }
      for (final metric in path.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_TrimsPainter old) =>
      old.main != main || old.outer != outer || old.inner != inner;
}
