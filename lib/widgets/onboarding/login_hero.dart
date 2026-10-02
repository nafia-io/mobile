import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../nafia_mark.dart';

/// The login screen's hero: the Nafia mark, solid white, at the centre of the
/// things Nafia is for, drifting on two soft orbit rings — a sadaqah coin, a Hajj
/// goal, a bank card, the scale of zakat, a sprig of wheat (Al-Baqarah 2:261), a
/// receipt. (The onboarding tour is arches; this is deliberately a different
/// picture.)
///
/// The objects are small and drawn flat — no glow, no blur — so they accompany the
/// mark rather than compete with it. Everything is laid out on a 390×480 design
/// canvas scaled to fit [height] and the available width. When there is too little
/// room for the objects, only the mark is drawn: a cramped orbit would be worse
/// than none. Each object bobs gently on its own phase; with the system's
/// reduce-motion setting on, they hold still.
class LoginHero extends StatefulWidget {
  const LoginHero({super.key, required this.height, this.drift = true});

  final double height;

  /// Whether the objects bob. Off for reduce-motion (handled here too) and for
  /// tests, where a never-ending animation would stop the page ever settling.
  final bool drift;

  /// Design canvas, and the least hero height at which the objects are drawn.
  static const designSize = Size(390, 480);
  static const minHeightForObjects = 300.0;

  /// The mark's width on the design canvas, and its centre.
  static const markWidth = 150.0;
  static const markCentre = Offset(195, 235);

  /// Radii of the two dashed orbit rings, on the design canvas. The painter draws
  /// them and the objects are placed *on* them from the same numbers, so a ring
  /// and the things riding it cannot drift apart.
  static const innerOrbit = 135.0;
  static const outerOrbit = 172.0;

  /// The circle the objects ride: midway between the two rings.
  static const floaterOrbit = (innerOrbit + outerOrbit) / 2;

  @override
  State<LoginHero> createState() => _LoginHeroState();
}

/// One floating object, riding an orbit ring on the design canvas.
///
/// What sits on the ring is the object's *visible shape*, not its SVG canvas: the
/// canvases carry room for shadows and badges, so their centres are up to ~5% of
/// the canvas away from where the eye sees the object's middle. [ink] says where
/// that middle is, and the canvas is shifted (and, since it is tilted about its
/// own centre, un-rotated) so [ink] — not the canvas — lands on the ring.
class LoginFloater {
  const LoginFloater(
    this.asset,
    this.orbit,
    this.angle,
    this.width,
    this.aspect,
    this.degrees,
    this.ink, {
    this.phase = 0,
  });

  final String asset;

  /// The ring's radius, and where on it the object's middle sits: degrees
  /// clockwise from 3 o'clock.
  final double orbit;
  final double angle;

  /// The SVG canvas's width on the design canvas, and its height ÷ width. The
  /// canvases are not square (the card is 190×132, the wheat 188×234).
  final double width;
  final double aspect;

  /// Tilt, in degrees clockwise, about the canvas's centre.
  final double degrees;

  /// The visible shape's centre as a fraction of the canvas (0.5, 0.5 is the
  /// canvas's own centre). Measured from the rendered asset — the mean of its
  /// bounding box's centre and its ink's centre of mass —
  /// and pinned by `login_objects_test.dart`, so a redrawn asset fails there
  /// rather than drifting off its ring.
  final Offset ink;
  final double phase;

  double get height => width * aspect;

  /// The point on the ring the object's middle sits on.
  Offset get ringPoint {
    final a = angle * math.pi / 180;
    return LoginHero.markCentre + Offset(math.cos(a), math.sin(a)) * orbit;
  }

  /// Where the SVG canvas's own centre goes, so that its tilted visible middle
  /// lands on [ringPoint].
  Offset get centre {
    final d = Offset((ink.dx - 0.5) * width, (ink.dy - 0.5) * height);
    final t = degrees * math.pi / 180;
    final rotated = Offset(
      d.dx * math.cos(t) - d.dy * math.sin(t),
      d.dx * math.sin(t) + d.dy * math.cos(t),
    );
    return ringPoint - rotated;
  }

  /// How far it bobs, on the design canvas.
  double get bob => 4;
}

/// The six objects sit one every 60° (starting at 3 o'clock) on a single circle
/// midway between the two dashed rings, so the gaps between neighbours are equal
/// and the objects ride the band the rings mark out.
///
/// Widths are the *SVG canvas's* width on the design canvas — the wheat's canvas
/// is wider than its sprig, so its number looks bigger than the rest while
/// drawing smaller (about 60px of sprig). Objects are kept to roughly half the
/// mark's width or less, so the mark is what the eye lands on. Aspects are the
/// assets' own (`assets/illustrations/login/*.svg`).
@visibleForTesting
const loginFloaters = [
  LoginFloater(
    'scale',
    LoginHero.floaterOrbit,
    0,
    63,
    170 / 190,
    6,
    Offset(0.4941, 0.5128),
    phase: 0.12,
  ),
  LoginFloater(
    'receipt',
    LoginHero.floaterOrbit,
    60,
    59,
    190 / 170,
    8,
    Offset(0.5223, 0.4518),
    phase: 0.80,
  ),
  LoginFloater(
    'wheat',
    LoginHero.floaterOrbit,
    120,
    64,
    234 / 188,
    -10,
    Offset(0.4978, 0.4967),
    phase: 0.45,
  ),
  LoginFloater(
    'card',
    LoginHero.floaterOrbit,
    180,
    69,
    132 / 190,
    -12,
    Offset(0.5030, 0.4758),
    phase: 0.66,
  ),
  LoginFloater(
    'coin',
    LoginHero.floaterOrbit,
    240,
    48,
    140 / 140,
    -12,
    Offset(0.4923, 0.5534),
    phase: 0.00,
  ),
  LoginFloater(
    'goal',
    LoginHero.floaterOrbit,
    300,
    54,
    150 / 150,
    8,
    Offset(0.4988, 0.4588),
    phase: 0.33,
  ),
];

class _LoginHeroState extends State<LoginHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );

  /// Whether the objects are bobbing. At rest they sit exactly on their ring —
  /// the bob is centred on it, and a phase offset must not leave them beside it.
  bool _bobbing = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context) || !widget.drift;
    _bobbing = !reduce;
    if (reduce) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void didUpdateWidget(LoginHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.drift != widget.drift) didChangeDependencies();
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const design = LoginHero.designSize;
          final withObjects = widget.height >= LoginHero.minHeightForObjects;
          final k = withObjects
              ? math.min(
                  constraints.maxWidth / design.width,
                  widget.height / design.height,
                )
              : math.min(1.0, widget.height / 150);
          return RepaintBoundary(
            child: Center(child: withObjects ? _full(k) : _markOnly(k)),
          );
        },
      ),
    );
  }

  Widget _markOnly(double k) => _Mark(width: LoginHero.markWidth * k);

  Widget _full(double k) {
    const design = LoginHero.designSize;
    return SizedBox(
      width: design.width * k,
      height: design.height * k,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: CustomPaint(painter: _OrbitPainter(k))),
          for (final f in loginFloaters)
            AnimatedBuilder(
              animation: _drift,
              builder: (context, child) {
                final t = (_drift.value + f.phase) * 2 * math.pi;
                return Positioned(
                  left: (f.centre.dx - f.width / 2) * k,
                  top:
                      (f.centre.dy - f.height / 2) * k +
                      (_bobbing ? math.sin(t) * f.bob * k : 0),
                  width: f.width * k,
                  child: child!,
                );
              },
              child: ExcludeSemantics(
                child: Transform.rotate(
                  angle: f.degrees * math.pi / 180,
                  child: SvgPicture.asset(
                    'assets/illustrations/login/${f.asset}.svg',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            top:
                LoginHero.markCentre.dy * k -
                _markHeight(LoginHero.markWidth * k) / 2,
            child: Center(child: _Mark(width: LoginHero.markWidth * k)),
          ),
        ],
      ),
    );
  }
}

double _markHeight(double width) => width * 192 / 401;

/// The Nafia mark in solid white. The login screen's own backdrop is the blue, so
/// the gradient version (which fades to cream) would not match it here.
class _Mark extends StatelessWidget {
  const _Mark({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Nafia',
    image: true,
    child: NafiaMark(height: _markHeight(width), white: true),
  );
}

/// A smaller white mark by itself, for when something else (the keyboard) has
/// taken the room the full hero needs.
class LoginMark extends StatelessWidget {
  const LoginMark({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Nafia',
    image: true,
    child: NafiaMark(height: height, white: true),
  );
}

/// Two dashed rings round the mark — the "orbits" the objects drift on — and a
/// scatter of stars.
class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.k);

  final double k;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * k.clamp(0.6, 1.2);
    final centre = Offset(
      LoginHero.markCentre.dx * k,
      LoginHero.markCentre.dy * k,
    );
    for (final r in const [LoginHero.innerOrbit, LoginHero.outerOrbit]) {
      _dashedCircle(canvas, centre, r * k, paint, dash: 5 * k, gap: 6 * k);
    }
    final star = Paint();
    for (final (dx, dy, r, a) in const [
      (150.0, 52.0, 2.4, .55),
      (228.0, 62.0, 1.6, .4),
      (22.0, 176.0, 1.8, .4),
      (368.0, 176.0, 2.0, .45),
      (352.0, 356.0, 1.6, .35),
      (42.0, 352.0, 2.0, .45),
      (196.0, 462.0, 1.6, .35),
    ]) {
      canvas.drawCircle(
        Offset(dx * k, dy * k),
        r * k,
        star..color = Colors.white.withValues(alpha: a),
      );
    }
  }

  void _dashedCircle(
    Canvas canvas,
    Offset c,
    double r,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    final path = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + dash, m.length)), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) => old.k != k;
}
