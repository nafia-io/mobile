import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/theme.dart';
import '../../models/app_notification.dart';
import '../../providers/notifications_provider.dart';
import '../../utils/notification_route.dart';
import '../../utils/notification_style.dart';
import '../animated_banner.dart';

/// How long a thrown card takes to clear the screen, and how long one springs
/// back when the throw didn't carry.
const kNotificationThrowDuration = Duration(milliseconds: 260);
const kNotificationSpringDuration = Duration(milliseconds: 340);

/// How long a dismissed card takes to leave the pile for good.
const kNotificationDismissDuration = Duration(milliseconds: 300);

/// How long the deck takes to close the gap a departed card left behind.
const kNotificationCollapseDuration = Duration(milliseconds: 280);

/// The home screen's notification deck: a physical stack of cards.
///
/// Everything shown here is a server decision (`GET /notifications/feed`); this
/// widget's whole job is to render several of them without any one burying the
/// others, in the smallest amount of the home screen's most contested space.
///
/// ## Why a stack, and why it is drag-driven
///
/// This has been three things. It was a `Stack` of every card offset by
/// `AnimatedSlide` — which leaked, because `AnimatedSlide` offsets by each child's
/// *own* size and a `Stack` takes its tallest child's height, so a taller card
/// behind hung out below the front one and showed its body text through the gap.
/// Then it was a `PageView` with a dot row, which fixed the leak but was a *page
/// swap*: nothing about it said "these are stacked", and the dots cost ~32px of
/// the home screen to say what the stack should be saying itself.
///
/// It is now what it always should have been. Cards sit in a real pile — each one
/// behind is scaled down, pushed down, and fanned by a degree or two about a pivot
/// **below** the deck, the way a hand-squared stack of paper actually sits. A
/// horizontal drag lifts the top card off that pivot so it swings and rotates
/// under the thumb, and every card behind rises through the pile **in step with
/// the drag** — scale, offset and tilt all interpolate on the same progress value.
/// Let go past the commit point and the card is thrown clear and lands at the
/// bottom of the pile; let go short and it springs back with a little overshoot.
///
/// That interpolation is the whole point: because the second card is *already* at
/// the front card's exact transform by the time the throw completes, swapping the
/// order underneath is invisible. There is no cut, no cross-fade, and no frame
/// where the user can see the trick.
///
/// **No counter and no dots.** The depth of the pile is the count — you can see
/// there are more, and roughly how many, without a number. A stack that has to be
/// captioned "1/3" is a stack that isn't reading as one.
///
/// **The throw cycles; it never dismisses.** Dismissal is the × alone. The two are
/// deliberately different gestures because they have very different consequences:
/// moving through the pile is free and reversible, dismissing is permanent and
/// server-side. A swipe-to-dismiss deck makes the cheap gesture do the expensive
/// thing, and a user flicking through three cards would silently destroy two.
class HomeNotificationStack extends ConsumerStatefulWidget {
  const HomeNotificationStack({super.key});

  @override
  ConsumerState<HomeNotificationStack> createState() =>
      _HomeNotificationStackState();
}

class _HomeNotificationStackState extends ConsumerState<HomeNotificationStack> {
  @override
  void initState() {
    super.initState();
    // Fires and is not awaited: the home screen paints with an empty deck and the
    // cards animate in when they arrive. Joins the splash's warm-up if that is
    // still in flight rather than issuing a second request.
    Future.microtask(() => ref.read(notificationsProvider.notifier).warmUp());
  }

  @override
  Widget build(BuildContext context) {
    final cards = ref.watch(homeNotificationsProvider);

    return AnimatedBanner(
      visible: cards.isNotEmpty,
      // Applied only while there is something to show — a hidden deck stays truly
      // zero-height, so it never leaves a gap above Quick Actions.
      margin: const EdgeInsets.only(bottom: 14),
      child: cards.isEmpty
          ? null
          : _Deck(
              cards: cards,
              onDismiss: (n) =>
                  ref.read(notificationsProvider.notifier).dismiss(n.id),
            ),
    );
  }
}

// ── The pile's geometry ──────────────────────────────────────────────────────
//
// One entry per depth, so a card's resting transform is a lookup rather than a
// formula, and the numbers that decide how the stack *looks* all sit together.
// Depth is continuous during a drag (a card at 0.4 is 40% of the way forward),
// so every one of these is interpolated, never stepped.

/// How many cards are drawn behind the front one. Three layers total is where a
/// pile stops reading as "a few more" and starts reading as clutter.
const int _maxDepth = 2;

const List<double> _depthScale = [1.0, 0.945, 0.895];
const List<double> _depthY = [0.0, 8.0, 15.0];

/// Radians. Alternating sign is what makes it read as hand-stacked paper rather
/// than a machined fan — a real pile is never square.
const List<double> _depthTilt = [0.0, -0.021, 0.017];

/// Slack under the pile for the deepest card's offset, plus a little for the
/// overhang a tilted card's corner adds.
const double _tiltOverhang = 3;

/// Everything rotates about a point well below the deck, so a dragged card swings
/// like paper pinned at the bottom instead of spinning about its middle.
const Alignment _pivot = Alignment(0, 2.4);

/// How far the card moves per pixel of actual finger travel. Below 1 so the
/// card trails the thumb slightly instead of tracking it 1:1 — the deck sits
/// inside the home screen's own scroll view, and a card that moves exactly as
/// fast as the finger reads as twitchy next to a page that's already moving
/// underneath it. Applied to every drag sample, so it also scales down the
/// effective commit/tilt distance without those constants needing to change.
const double _dragDamping = 0.72;

/// How far the top card must travel before letting go throws it rather than
/// springing it back, as a fraction of the deck's width.
const double _commitFraction = 0.28;

/// …or how fast it must be going. A short, quick flick should commit even though
/// it never covered the distance.
const double _commitVelocity = 620;

/// Radians of tilt the top card picks up across a full deck-width of drag.
const double _dragTilt = 0.17;

// How a dismissed card leaves. Up and out, because sideways already means "put
// this at the back of the pile" — the two exits have to be told apart at a
// glance, and direction is the cheapest way to do it.
const double _dismissRise = -76;
const double _dismissShrink = 0.10;
const double _dismissTilt = -0.05;

const double _cardRadius = 16;

class _Deck extends StatefulWidget {
  const _Deck({required this.cards, required this.onDismiss});

  final List<AppNotification> cards;
  final ValueChanged<AppNotification> onDismiss;

  @override
  State<_Deck> createState() => _DeckState();
}

class _DeckState extends State<_Deck> with TickerProviderStateMixin {
  /// Index into [widget.cards] of whichever card is currently on top. The list
  /// itself is never reordered — the server owns that order, and rotating a copy
  /// of it locally would fight every rebuild.
  int _top = 0;

  /// Horizontal offset of the top card, in pixels. Driven by the thumb while a
  /// drag is live and by [_throw] once it is let go.
  double _drag = 0;

  double _width = 0;

  /// True only between a drag starting and it ending or being cancelled.
  bool _dragging = false;

  /// Bumped every time a settle animation is superseded, so a stale completion
  /// callback can tell that it no longer speaks for the deck. See [_supersede].
  int _settleToken = 0;

  /// True while the top card is flying away for good. The deck stops taking drags
  /// and the × stops responding — the card is already leaving, and a second tap
  /// would dismiss whatever rose behind it.
  bool _dismissing = false;

  late final AnimationController _throw = AnimationController(vsync: this)
    ..addListener(
      () => setState(() => _drag = _throwTween.transform(_throw.value)),
    );

  /// Fades the card that was just thrown back in at the bottom of the pile. It
  /// left the screen at full opacity, so without this it teleports into the back
  /// of the stack — the one seam the interpolation can't hide by itself.
  late final AnimationController _land = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  )..addListener(() => setState(() {}));

  /// Drives a dismissal. Deliberately its own controller rather than a third mode
  /// on [_throw]: a dismissal and a throw can't overlap, but they read the value
  /// through different curves and unpicking that from one controller was worse.
  late final AnimationController _dismiss = AnimationController(
    vsync: this,
    duration: kNotificationDismissDuration,
  )..addListener(() => setState(() {}));

  _Tween _throwTween = const _Tween(0, 0);

  @override
  void dispose() {
    _throw.dispose();
    _land.dispose();
    _dismiss.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_Deck oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The dismiss flight has landed and fresh props reflecting the removal have
    // now arrived — release the hold here, in the same frame the shorter deck
    // first builds, so the swap underneath is seamless. Doing it in _dismiss's
    // completion callback instead drops the card back to its resting transform
    // for a frame before the rebuild catches up: barely visible mid-pile, but
    // glaring on the last card, where AnimatedBanner then caches that
    // fully-drawn card and collapses it (vanish → reappear → shrink away).
    // When the dismissed card *was* the last one, this _Deck is retained by
    // AnimatedBanner as its identical cached child and is never handed new
    // props, so this never runs and the card stays gone through the collapse.
    if (_dismissing && !_dismiss.isAnimating) _dismissing = false;
    // A dismissal shortens the deck. The card at _top was the one removed, so the
    // next one has already slid into that index — only the wrap needs fixing.
    if (widget.cards.isNotEmpty && _top >= widget.cards.length) {
      _top = _top % widget.cards.length;
    }
    // The deck changed under a card that is sitting off-centre with no gesture
    // and no animation to bring it home — a dismissal or an expiry landing
    // between a cancelled drag and its settle. Put it back rather than leaving
    // the pile crooked.
    if (!_dragging && _drag != 0 && !_throw.isAnimating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_dragging && _drag != 0 && !_throw.isAnimating)
          _springBack();
      });
    }
  }

  /// 0 at rest, 1 once the top card has travelled far enough that the card behind
  /// has fully taken its place. Every depth in the pile is interpolated on this.
  double get _progress {
    if (_width <= 0) return 0;
    return (_drag.abs() / (_width * _commitFraction)).clamp(0.0, 1.0);
  }

  void _onDragStart(DragStartDetails _) {
    _supersede();
    _dragging = true;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    setState(() => _drag += details.delta.dx * _dragDamping);
  }

  void _onDragEnd(DragEndDetails details) {
    _dragging = false;
    _settle(velocity: details.primaryVelocity ?? 0);
  }

  /// The gesture died without ever ending — the page's own vertical scroll
  /// claiming a diagonal swipe is the everyday case, and a system back-swipe or
  /// an incoming call are others.
  ///
  /// Nothing else settles the card if this is unhandled: `onHorizontalDragEnd`
  /// simply never fires and the top card is **left hanging** wherever the thumb
  /// was when the arena was lost, tilted and half off the pile, until something
  /// else happens to rebuild the deck. It is settled here on distance alone,
  /// since a cancelled gesture reports no velocity to judge intent by.
  void _onDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _settle(velocity: 0);
  }

  /// The single exit from a live drag: the card either carries on and lands at
  /// the back of the pile, or it goes home. It never stays where it was let go.
  void _settle({required double velocity}) {
    final travelled = _width > 0 && _drag.abs() >= _width * _commitFraction;
    final flicked = velocity.abs() >= _commitVelocity;
    if (!travelled && !flicked) return _springBack();

    // A flick decides the direction even if the thumb ended up back near centre;
    // otherwise the direction is simply where the card was left.
    final sign = flicked ? velocity.sign : (_drag.isNegative ? -1.0 : 1.0);
    _throwOff(sign);
  }

  /// Invalidates whatever settle animation is in flight and stops it.
  ///
  /// A plain `.then` on the `TickerFuture` an `AnimationController` hands back
  /// fires **even when the controller is stopped** — only `.orCancel` reports the
  /// cancellation. So without a token, grabbing a card mid-throw runs that
  /// throw's completion anyway: the pile advances and `_drag` is zeroed out from
  /// under a thumb that is still holding the card.
  int _supersede() {
    _throw.stop();
    return ++_settleToken;
  }

  void _springBack() => _settleTo(
    0,
    duration: kNotificationSpringDuration,
    // A touch of overshoot: paper let go under tension doesn't stop dead.
    curve: Curves.easeOutBack,
    onArrived: () => setState(() => _drag = 0),
  );

  void _throwOff(double sign) => _settleTo(
    sign * _width * 1.25,
    duration: kNotificationThrowDuration,
    curve: Curves.easeInCubic,
    onArrived: () {
      setState(() {
        // By now the card behind is sitting at exactly the front card's
        // resting transform, so advancing the order and zeroing the drag in
        // the same frame is invisible — there is no cut to see.
        _top = (_top + 1) % widget.cards.length;
        _drag = 0;
        _throwTween = const _Tween(0, 0);
      });
      _land.forward(from: 0);
    },
  );

  /// Lifts the top card off the pile and away, then tells the server.
  ///
  /// Sideways already means "put this at the back", so a dismissal has to leave in
  /// a direction nothing else uses or the two become indistinguishable — it goes
  /// **up and out**, shrinking and fading, with a touch of anticipation (the card
  /// dips a few pixels before it flies, which is what `easeInBack` buys). The pile
  /// closes up underneath on the very same depth interpolation a throw uses, so
  /// dismissing and cycling feel like one mechanism with two exits.
  ///
  /// The animation runs **before** the notifier is told. `dismiss` is optimistic —
  /// it drops the card from state the moment it is called — so calling it first
  /// would delete the thing being animated and the card would simply vanish, which
  /// is exactly what it used to do.
  void _dismissTop() {
    if (_dismissing || widget.cards.isEmpty) return;
    // Any drag settle still in flight is now irrelevant, and must not fire its
    // completion into a pile that is about to lose a card.
    _supersede();
    setState(() {
      _dismissing = true;
      _drag = 0;
    });
    _dismiss.forward(from: 0).then((_) {
      if (!mounted) return;
      // Hand the removal to the notifier but leave _dismissing set and _dismiss
      // at its end value: the departing card has to hold its flown-out,
      // invisible state until the rebuild this triggers reaches
      // didUpdateWidget, which releases the hold. Clearing it here instead
      // flashes the card back to rest for a frame first. (_dismiss is reset by
      // the next forward(from: 0), so it needs no reset of its own.)
      // Removing index _top slides the next card into it, so _top already points
      // at whatever rose to the front. didUpdateWidget wraps it if it was last.
      widget.onDismiss(widget.cards[_top.clamp(0, widget.cards.length - 1)]);
    });
  }

  /// Runs [_drag] from where it is to [target] over [duration].
  ///
  /// The `reset()` is the whole reason this is a shared function rather than two
  /// inline cascades. `_throw` is a bare 0..1 controller, and `animateTo(1)` on a
  /// controller **already sitting at 1 completes in the same frame** — so the
  /// first settle of the session animated and every single one after it snapped
  /// the card instantly to its destination. Resetting to 0 first is what makes
  /// the spring and the throw actually play, every time.
  void _settleTo(
    double target, {
    required Duration duration,
    required Curve curve,
    required VoidCallback onArrived,
  }) {
    final token = _supersede();
    // Set before the reset: the reset drives the listener, which reads this.
    _throwTween = _Tween(_drag, target);
    _throw
      ..duration = duration
      ..reset();
    _throw.animateTo(1, curve: curve).then((_) {
      if (!mounted || token != _settleToken) return;
      onArrived();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    final n = cards.length;
    final visibleDepth = math.min(n - 1, _maxDepth);
    final gutter = visibleDepth == 0
        ? 0.0
        : _depthY[visibleDepth] + _tiltOverhang;
    // A dismissal drives the pile through the same depth interpolation a throw
    // does — the cards behind rise identically whichever way the top one leaves.
    final progress = _dismissing
        ? Curves.easeOutCubic.transform(_dismiss.value)
        : _progress;

    return Column(
      // min, not the default max: `AnimatedBanner` reveals the deck through a
      // `SizeTransition`, whose `Align` hands the child loose constraints all the
      // way down the screen, and a bare `Stack` takes every pixel of them.
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // Read during layout rather than stored in state: the commit distance
            // and the throw target are both fractions of it, and a stale width
            // after a rotation would make the gesture feel wrong.
            _width = constraints.maxWidth;
            return GestureDetector(
              // A drag, never a Dismissible: this moves through the pile and must
              // never destroy a card. See the class doc.
              onHorizontalDragStart: n > 1 && !_dismissing
                  ? _onDragStart
                  : null,
              onHorizontalDragUpdate: n > 1 && !_dismissing
                  ? _onDragUpdate
                  : null,
              onHorizontalDragEnd: n > 1 && !_dismissing ? _onDragEnd : null,
              onHorizontalDragCancel: n > 1 && !_dismissing
                  ? _onDragCancel
                  : null,
              // Closes the gap a departed card leaves. The pile's own height is
              // `tallest card + gutter`, and the gutter steps down as the pile
              // gets shorter (18px behind three cards, 11 behind two, 0 for one)
              // — so without this, dismissing snapped Quick Actions and everything
              // under it upward by several pixels in a single frame, right at the
              // end of an otherwise smooth exit.
              //
              // Safe here specifically because nothing about a *drag* changes the
              // deck's size: the transforms don't affect layout and the sizer is
              // fixed, so this can only ever fire when the set of cards changes.
              // `topCenter` keeps the cards pinned while the space below closes,
              // and `Clip.none` is essential — the default would clip a thrown
              // card at the deck's edge instead of letting it fly clear.
              child: AnimatedSize(
                duration: kNotificationCollapseDuration,
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                clipBehavior: Clip.none,
                child: Stack(
                  // The thrown card leaves the deck's bounds, and a tilted card's
                  // corners sit just outside it.
                  clipBehavior: Clip.none,
                  children: [
                    // The sizer. Every card laid out invisibly and inertly, so the
                    // pile is as tall as its tallest member and no card resizes as
                    // it rises through the stack — cards in a pile are the same
                    // size, and a stack whose height changed mid-drag would jolt
                    // everything below it while the thumb was still down.
                    Padding(
                      padding: EdgeInsets.only(bottom: gutter),
                      child: Stack(
                        children: [
                          for (final card in cards)
                            Opacity(
                              opacity: 0,
                              child: IgnorePointer(
                                child: ExcludeSemantics(
                                  child: _NotificationCard(
                                    notification: card,
                                    onDismiss: () {},
                                    measuring: true,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Deepest first, so the top card paints last.
                    for (var slot = visibleDepth; slot >= 0; slot--)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        bottom: gutter,
                        child: _StackedCard(
                          notification: cards[(_top + slot) % n],
                          slot: slot,
                          progress: progress,
                          dragX: _drag,
                          width: _width,
                          // Only the deepest card needs the landing fade, and only
                          // when one has just been thrown there.
                          landing: slot == visibleDepth ? _land.value : 1,
                          isFront: slot == 0,
                          dismissT: slot == 0 && _dismissing
                              ? _dismiss.value
                              : 0,
                          onDismiss: _dismissTop,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// A plain (from, to) double interpolation. `Tween.transform` needs an `Animation`
/// to be useful and this is driven by a raw controller value.
class _Tween {
  const _Tween(this.from, this.to);
  final double from;
  final double to;
  double transform(double t) => from + (to - from) * t;
}

/// One card in the pile, placed by its **effective** depth.
///
/// Effective depth is `slot - progress`: at rest a card sits at its slot, and as
/// the top card is dragged clear every card behind slides continuously forward
/// through the pile. That single number drives scale, offset, tilt and shadow
/// together, which is what makes the whole stack move as one object rather than
/// as a set of independently animating widgets.
class _StackedCard extends StatelessWidget {
  const _StackedCard({
    required this.notification,
    required this.slot,
    required this.progress,
    required this.dragX,
    required this.width,
    required this.landing,
    required this.isFront,
    required this.onDismiss,
    this.dismissT = 0,
  });

  final AppNotification notification;
  final int slot;
  final double progress;
  final double dragX;
  final double width;
  final double landing;
  final bool isFront;
  final VoidCallback onDismiss;

  /// 0 normally; runs 0→1 while this card is being dismissed. Raw, not eased —
  /// the flight and the pile closing behind it read it through different curves.
  final double dismissT;

  static double _at(List<double> table, double depth) {
    final d = depth.clamp(0.0, (table.length - 1).toDouble());
    final i = d.floor();
    final j = math.min(i + 1, table.length - 1);
    return lerpDouble(table[i], table[j], d - i)!;
  }

  @override
  Widget build(BuildContext context) {
    final depth = slot - progress;
    final leaving = dismissT > 0;
    // `easeInBack` dips below zero before it climbs, so the card sinks a few
    // pixels into the pile before it flies — the wind-up that makes the exit read
    // as deliberate rather than as the card being deleted out from under you.
    final flight = leaving ? Curves.easeInBack.transform(dismissT) : 0.0;

    // The top card is the only one that follows the thumb; the rest only rise.
    final dx = isFront ? dragX : 0.0;
    final tilt = leaving
        ? _dismissTilt * flight
        : isFront
        ? (width <= 0 ? 0.0 : dragX / width * _dragTilt)
        : _at(_depthTilt, depth);
    final scale = leaving
        ? 1 - _dismissShrink * flight
        : _at(_depthScale, depth.clamp(0.0, _maxDepth.toDouble()));
    final dy = leaving
        ? _dismissRise * flight
        : _at(_depthY, depth.clamp(0.0, _maxDepth.toDouble()));
    // Fades over the last stretch of the throw so the card is gone before it is
    // reordered to the back, and fades back in as it lands there. A dismissed card
    // fades faster than it flies, so it is invisible well before it stops.
    final opacity = leaving
        ? (1 - dismissT * 1.6).clamp(0.0, 1.0)
        : isFront
        ? (width <= 0
              ? 1.0
              : (1 - (dragX.abs() / width - 0.45) / 0.35).clamp(0.0, 1.0))
        : landing;

    return IgnorePointer(
      // Only the top card takes taps. Without this the × of a card two layers
      // back is still hit-testable through the one on top of it.
      ignoring: !isFront,
      child: Opacity(
        opacity: opacity,
        child: Transform(
          alignment: _pivot,
          transform: Matrix4.identity()
            ..translateByDouble(dx, dy, 0, 1)
            ..rotateZ(tilt)
            ..scaleByDouble(scale, scale, 1, 1),
          child: _NotificationCard(
            key: ValueKey(
              'deck-${isFront ? 'front' : 'behind'}-${notification.id}',
            ),
            notification: notification,
            // Lifted off the pile as it is dragged, so the throw reads as picking
            // the card up rather than sliding it across the one beneath.
            elevation: isFront
                ? 1 - depth * 0.5
                : (1 - depth * 0.5).clamp(0.0, 1.0),
            onDismiss: onDismiss,
          ),
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    super.key,
    required this.notification,
    required this.onDismiss,
    this.elevation = 1,
    this.measuring = false,
  });

  final AppNotification notification;
  final VoidCallback onDismiss;

  /// True for the invisible copies that size the pile. Everything that affects
  /// layout is kept and everything interactive is dropped — a hidden copy has no
  /// business owning an `InkWell` or a close button, and leaving them there put
  /// a second, unreachable × in the tree for every card on the deck.
  final bool measuring;

  /// 0 at the back of the pile, 1 at the front, above 1 while being lifted. Only
  /// the shadow reads it — depth is otherwise carried by scale, offset and tilt.
  final double elevation;

  @override
  Widget build(BuildContext context) {
    final palette = paletteFor(notification.style, context);
    // Checked up front so a card pointing at a screen this build doesn't have
    // simply isn't tappable, rather than pushing the user onto an error page.
    final tappable =
        !measuring &&
        isNavigableRoute(GoRouter.of(context), notification.actionRoute);
    final lift = elevation.clamp(0.0, 1.6);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Fill lives on the inner Container (as a gradient, for the glass sheen)
    // rather than on the Material itself — this widget's build() re-runs on
    // every drag frame while a card is being dragged, so the fill has to stay
    // a cheap decoration property, never a BackdropFilter/extra paint layer.
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(_cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(_cardRadius),
        onTap: tappable
            ? () => openNotificationRoute(
                context,
                notification.actionRoute,
                notificationId: notification.id,
              )
            : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_cardRadius),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.5],
              colors: [
                Color.alphaBlend(
                  Colors.white.withValues(alpha: isDark ? 0.05 : 0.4),
                  palette.surface,
                ),
                palette.surface,
              ],
            ),
            border: Border.all(color: palette.border),
            // Neutral and soft, never the accent: on a pile, the shadow's job is
            // to separate one card's edge from the one under it, and a coloured
            // glow at three depths would just muddy the tints.
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05 * lift),
                blurRadius: 10 * lift,
                offset: Offset(0, 3 * lift),
              ),
            ],
          ),
          child: Row(
            // Centred, not top-aligned: every card is stretched to the pile's
            // shared height, so a one-line card top-aligned would sit with all its
            // slack below the text and read as mis-padded.
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: palette.iconPlate,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  notificationIconFor(notification.icon),
                  color: palette.accent,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: palette.onSurface(context),
                      ),
                    ),
                    if (notification.body != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        notification.body!,
                        // Two lines, so the pile's height stays predictable and a
                        // long body can't shove the page below it around.
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: palette.onSurfaceMuted(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                width: 32,
                height: 32,
                child: notification.dismissible && !measuring
                    ? IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: context.nc.textMuted,
                        ),
                        padding: EdgeInsets.zero,
                        tooltip: 'Dismiss',
                        onPressed: onDismiss,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
