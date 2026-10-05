import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'trial_started_clock.dart';

/// The gated part of onboarding — the paywall, then connect a bank — and the
/// one continuous shot between them once someone subscribes ("its root
/// firm", the Figma storyboard): the button closes into a tick, dawn breaks on
/// the paywall's good tree and the trial is welcomed, then the camera follows
/// the tree's root down until it becomes the finial of the connect-a-bank arch,
/// which draws itself, and the connect step settles in.
///
/// It owns the clock ([TrialStartedClock]) and the two things neither screen
/// can do alone — the camera, which moves the paywall up and the connect step
/// up into its place by the same amount, and the root, drawn between the two
/// screens' markers (`rootMarkerKey` on each) — and hands the clock to both
/// builders, which play their own parts of the shot.
///
/// * [showPaywall] only: the paywall, with no clock.
/// * [showConnect] only: the connect step, with no clock (a relaunch there).
/// * [play]: the shot, once. Afterwards the paywall is gone from the tree and
///   the connect step stays on the finished clock — the same State, so a tap
///   on its button mid-arrival is not lost.
///
/// A tap anywhere skips to the end, which fades in. Under reduce-motion there
/// is no shot: the connect step is simply there. [onHaptic] is a test seam.
class SubscribeTransition extends StatefulWidget {
  const SubscribeTransition({
    super.key,
    required this.showPaywall,
    required this.showConnect,
    required this.play,
    required this.paywall,
    required this.connect,
    this.onHaptic,
  });

  final bool showPaywall;
  final bool showConnect;
  final bool play;
  final Widget Function(TrialStartedClock? clock, Key rootMarkerKey) paywall;
  final Widget Function(TrialStartedClock? clock, Key rootMarkerKey) connect;
  final void Function(TrialHaptic haptic)? onHaptic;

  @override
  State<SubscribeTransition> createState() => _SubscribeTransitionState();
}

class _SubscribeTransitionState extends State<SubscribeTransition>
    with TickerProviderStateMixin {
  late final AnimationController _shot = AnimationController(
    vsync: this,
    duration: TrialStartedClock.duration,
  );
  late final TrialStartedClock _clock = TrialStartedClock(_shot);

  /// Fades the end in after a skip.
  late final AnimationController _skipFade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: 1,
  );

  final _treeRoot = GlobalKey(debugLabel: 'tree root');
  final _archRoot = GlobalKey(debugLabel: 'arch root');
  final _stack = GlobalKey(debugLabel: 'transition stack');

  bool _started = false;
  bool _done = false;
  double _lastT = 0;

  /// Where the root starts and ends, in this widget's box, with the paywall
  /// where it stands and the connect step one camera-travel below its place.
  Offset? _rootFrom, _rootTo;
  Size? _measuredFor;

  @override
  void initState() {
    super.initState();
    _shot.addListener(_onTick);
    _shot.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _done = true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeStart();
  }

  @override
  void didUpdateWidget(SubscribeTransition old) {
    super.didUpdateWidget(old);
    _maybeStart();
  }

  void _maybeStart() {
    if (!widget.play || _started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _shot.value = 1;
      _done = true;
      return;
    }
    _shot.forward();
  }

  @override
  void dispose() {
    _shot.dispose();
    _skipFade.dispose();
    super.dispose();
  }

  void _onTick() {
    final t = _clock.t;
    // A skip jumps the clock; the beats it jumped over are not played.
    if (t - _lastT < 0.5) {
      for (final (at, haptic) in kTrialHaptics) {
        if (_lastT < at && at <= t) _feel(haptic);
      }
    }
    _lastT = t;
  }

  void _feel(TrialHaptic haptic) {
    final custom = widget.onHaptic;
    if (custom != null) return custom(haptic);
    switch (haptic) {
      case TrialHaptic.success:
        HapticFeedback.successNotification();
      case TrialHaptic.selection:
        HapticFeedback.selectionClick();
      case TrialHaptic.light:
        HapticFeedback.lightImpact();
      case TrialHaptic.medium:
        HapticFeedback.mediumImpact();
    }
  }

  void _skip() {
    if (_done) return;
    _skipFade.value = 0;
    _shot.value = 1;
    _skipFade.forward();
  }

  /// Finds the two ends of the root once both screens are laid out — before
  /// the camera moves, so they are in the shot's own frame. Measured again if
  /// the screen changes size.
  void _measure(Size size, [int attempts = 5]) {
    if (_measuredFor == size || _clock.t >= TrialStartedClock.cameraStart) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _measuredFor == size) return;
      final stack = _stack.currentContext?.findRenderObject() as RenderBox?;
      Offset? at(GlobalKey key) {
        final box = key.currentContext?.findRenderObject() as RenderBox?;
        if (stack == null || box == null || !box.attached) return null;
        return box.localToGlobal(Offset.zero, ancestor: stack);
      }

      final from = at(_treeRoot), to = at(_archRoot);
      if (from == null || to == null) {
        // Not laid out yet (the connect step mounts with the shot).
        if (attempts > 1) _measure(size, attempts - 1);
        return;
      }
      setState(() {
        _rootFrom = from;
        _rootTo = to;
        _measuredFor = size;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final playing = widget.play && _started && !_done;
    final finished = widget.play && _done;
    final showPaywall = widget.showPaywall && !finished;
    final showConnect = widget.showConnect;
    final clock = widget.play ? _clock : null;

    return LayoutBuilder(
      builder: (context, box) {
        final travel = box.maxHeight * TrialStartedClock.cameraTravel;
        if (playing) _measure(box.biggest);
        final stack = Stack(
          key: _stack,
          fit: StackFit.expand,
          children: [
            if (showPaywall)
              KeyedSubtree(
                key: const ValueKey('paywall'),
                child: IgnorePointer(
                  ignoring: playing,
                  child: AnimatedBuilder(
                    animation: _shot,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(0, -travel * (clock?.camera ?? 0)),
                      child: child,
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _FadeOut(
                          shot: _shot,
                          clock: clock,
                          child: widget.paywall(clock, _treeRoot),
                        ),
                        if (playing && _rootFrom != null && _rootTo != null)
                          IgnorePointer(
                            child: CustomPaint(
                              painter: _RootPainter(
                                clock: _clock,
                                from: _rootFrom!,
                                to: _rootTo!,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            if (showConnect)
              KeyedSubtree(
                key: const ValueKey('connect'),
                child: IgnorePointer(
                  ignoring: playing,
                  child: FadeTransition(
                    opacity: _skipFade,
                    child: AnimatedBuilder(
                      animation: _shot,
                      builder: (context, child) => Transform.translate(
                        offset: Offset(
                          0,
                          clock == null ? 0 : travel * (1 - clock.camera),
                        ),
                        child: child,
                      ),
                      child: widget.connect(clock, _archRoot),
                    ),
                  ),
                ),
              ),
          ],
        );
        // Always in the tree, so starting the shot does not rebuild — and
        // replay — the paywall underneath.
        return GestureDetector(
          behavior: playing
              ? HitTestBehavior.opaque
              : HitTestBehavior.deferToChild,
          onTap: playing ? _skip : null,
          child: Semantics(
            button: playing,
            label: playing ? 'Skip' : null,
            onTap: playing ? _skip : null,
            child: stack,
          ),
        );
      },
    );
  }
}

/// The paywall leaves as the camera passes it: whatever is still showing (the
/// tree) fades out once it is mostly off screen.
///
/// The same widgets with or without a [clock], so the paywall under it keeps
/// its State when the shot starts.
class _FadeOut extends StatelessWidget {
  const _FadeOut({
    required this.shot,
    required this.clock,
    required this.child,
  });

  final Animation<double> shot;
  final TrialStartedClock? clock;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: shot,
      child: child,
      builder: (context, child) => Opacity(
        opacity: 1 - (clock?.phase(4.3, 5.0, Curves.easeInOutCubic) ?? 0),
        child: child,
      ),
    );
  }
}

/// The tree's taproot, growing down from the trunk's foot to the foot of the
/// arch's finial: a gold line with a soft glow, drawn on as the camera follows
/// it, gone once the finial has taken over.
class _RootPainter extends CustomPainter {
  _RootPainter({required this.clock, required this.from, required this.to})
    : super(repaint: clock.animation);

  final TrialStartedClock clock;
  final Offset from, to;

  static const _gold = Color(0xFFE3B655);
  static const _pale = Color(0xFFF3E2B3);

  @override
  void paint(Canvas canvas, Size size) {
    // Fast at first, then easing onto the finial as the arch appears.
    final grown = clock.t < 4.0
        ? 0.5 * clock.phase(3.4, 4.0, Curves.easeInCubic)
        : 0.5 + 0.5 * clock.phase(4.0, 4.7);
    final fade = 1 - clock.phase(4.85, 5.3, Curves.easeInOutCubic);
    if (grown <= 0 || fade <= 0) return;

    final span = to.dy - from.dy;
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..cubicTo(
        from.dx - 6,
        from.dy + span * 0.26,
        to.dx + 9,
        from.dy + span * 0.55,
        to.dx,
        to.dy,
      );
    final shader = ui.Gradient.linear(from, to, [_gold, _pale]);
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = _gold.withValues(alpha: 0.45 * fade)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..shader = shader
      ..color = Colors.white.withValues(alpha: fade);
    // With a shader set, the paint's colour only lends its alpha: the fade.
    for (final m in path.computeMetrics()) {
      final drawn = m.extractPath(0, m.length * grown);
      canvas
        ..drawPath(drawn, glow)
        ..drawPath(drawn, line);
    }
  }

  @override
  bool shouldRepaint(_RootPainter old) =>
      old.from != from || old.to != to || old.clock != clock;
}
