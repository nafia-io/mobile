import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';

import '../../config/theme.dart';
import '../../models/transaction.dart';

/// A swipeable pile of review cards — a throw in **either** direction marks the
/// top card reviewed. Built on the home notification stack's principles, not
/// its code (that one cycles cards; this one consumes them):
///
/// - **One progress value moves the whole pile.** The cards behind sit at a
///   continuous depth (`slot - progress`), so as the top card leaves, the next
///   rises into its exact resting place; when the throw lands the list shifts
///   and nothing visibly jumps.
/// - **Every card keeps its element.** Slots are keyed by transaction id and
///   built with the same widget shape at every depth, so the card that rises to
///   the top is the same live card (its scroll position, its in-flight edits),
///   not a rebuilt copy.
/// - **The card is never left where the thumb let go.** A drag ends in a throw
///   or a spring home — including when the arena is lost mid-drag
///   (`onHorizontalDragCancel`) — and a stale animation's completion is
///   ignored via [_token].
/// - **Background cards are clipped to the deck's own box.** Only the actively
///   dragged/thrown top card is allowed to paint past it. That's what keeps a
///   fanned-out card from ever visually spilling over whatever sits above or
///   below the deck (a header, a footer button) — a guarantee that doesn't
///   depend on getting the fan's exact numbers right.
/// - **A card's own content is built once, not once per animation frame.**
///   `cardBuilder` is genuinely expensive — provider watches, a network
///   image, four editing rows — and a drag or throw updates 60 times a
///   second. Driving that from a plain `setState` would rerun all of it, for
///   every visible card, every frame, for no reason: only the *transform*
///   changes tick to tick, never the content. Each slot's `cardBuilder`
///   result is instead built once and handed to a [ValueListenableBuilder]
///   as its `child`, which Flutter reuses by reference — the drag itself
///   lives in [_drag], a plain [ValueNotifier] scoped to just that builder,
///   so a tick only ever rebuilds the cheap `Transform`/`Opacity` wrapper.
///
/// Undo puts a card back: when a card appears on top that wasn't in the pile,
/// it flies back in from the side it last left by.
class ReviewCardDeck extends StatefulWidget {
  final List<Transaction> cards;
  final Widget Function(BuildContext context, Transaction tx, bool isTop)
  cardBuilder;
  final ValueChanged<Transaction> onReviewed;

  const ReviewCardDeck({
    super.key,
    required this.cards,
    required this.cardBuilder,
    required this.onReviewed,
  });

  @override
  State<ReviewCardDeck> createState() => ReviewCardDeckState();
}

class ReviewCardDeckState extends State<ReviewCardDeck>
    with SingleTickerProviderStateMixin {
  /// How far (as a fraction of the width) a card must travel to be thrown.
  static const _commitFraction = 0.32;
  static const _commitVelocity = 900.0;

  /// Cards drawn behind the top one. More than two reads as clutter.
  static const _maxBehind = 2;

  late final AnimationController _anim = AnimationController(vsync: this);

  /// The drag/throw offset — deliberately a plain [ValueNotifier], not a
  /// `setState` field. See the class doc's performance note: this is what
  /// lets a 60fps tick rebuild only the cheap transform wrapper in each
  /// slot instead of every card's full (expensive) content.
  final ValueNotifier<Offset> _drag = ValueNotifier(Offset.zero);
  double get _dx => _drag.value.dx;
  double get _dy => _drag.value.dy;
  double _width = 1;
  bool _throwing = false;
  int _lastDirection = 1;
  int _token = 0;
  bool _crossedThreshold = false;

  @override
  void dispose() {
    _anim.dispose();
    _drag.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ReviewCardDeck old) {
    super.didUpdateWidget(old);
    final newTop = widget.cards.isEmpty ? null : widget.cards.first.id;
    final oldTop = old.cards.isEmpty ? null : old.cards.first.id;
    if (newTop == null || newTop == oldTop) return;
    final returning = !old.cards.any((t) => t.id == newTop);
    if (returning) {
      // Undo: fly back in from the side it left by.
      _drag.value = Offset(_lastDirection * _width * 1.25, -24);
      _animateTo(0, 0, const Duration(milliseconds: 380), Curves.easeOutCubic);
    } else if (!_throwing && _drag.value != Offset.zero) {
      // The pile changed under a displaced card with no gesture in flight.
      _animateTo(0, 0, const Duration(milliseconds: 300), Curves.easeOutBack);
    }
  }

  /// Throws the top card — the Done button, and screen readers' action.
  void throwTop([int direction = 1]) {
    if (_throwing || widget.cards.isEmpty) return;
    HapticFeedback.mediumImpact();
    _throw(direction, 0);
  }

  void _animateTo(
    double x,
    double y,
    Duration duration,
    Curve curve, {
    VoidCallback? then,
  }) {
    final token = ++_token;
    final fromX = _dx;
    final fromY = _dy;
    _anim
      ..stop()
      ..duration = duration
      // Reset is load-bearing: animateTo(1) on a controller already at 1
      // completes in the same frame, so every settle after the first would snap.
      ..reset();
    void tick() {
      if (!mounted || token != _token) return;
      final t = curve.transform(_anim.value);
      _drag.value = Offset(fromX + (x - fromX) * t, fromY + (y - fromY) * t);
    }

    _anim.addListener(tick);
    _anim.forward().whenCompleteOrCancel(() {
      _anim.removeListener(tick);
      if (!mounted || token != _token) return;
      then?.call();
    });
  }

  void _onStart(DragStartDetails _) {
    if (_throwing || widget.cards.isEmpty) return;
    ++_token; // a card caught mid-settle stays under the thumb
    _anim.stop();
    _crossedThreshold = false;
  }

  void _onUpdate(DragUpdateDetails d) {
    if (_throwing || widget.cards.isEmpty) return;
    _drag.value = _drag.value + Offset(d.delta.dx, d.delta.dy * 0.35);
    final past = _dx.abs() > _width * _commitFraction;
    if (past != _crossedThreshold) {
      _crossedThreshold = past;
      // A tick as the card crosses into "let go to review", and back.
      HapticFeedback.selectionClick();
    }
  }

  void _onEnd(DragEndDetails d) => _settle(d.primaryVelocity ?? 0);

  /// The arena was lost mid-drag (a vertical scroll claimed it): no velocity to
  /// read intent from, so decide on distance alone.
  void _onCancel() => _settle(0);

  void _settle(double velocity) {
    if (_throwing || widget.cards.isEmpty) return;
    final far = _dx.abs() > _width * _commitFraction;
    final fast = velocity.abs() > _commitVelocity && velocity.sign == _dx.sign;
    if (far || fast) {
      HapticFeedback.mediumImpact();
      _throw(_dx == 0 ? velocity.sign.toInt() : _dx.sign.toInt(), velocity);
    } else {
      _animateTo(0, 0, const Duration(milliseconds: 360), Curves.easeOutBack);
    }
  }

  void _throw(int direction, double velocity) {
    final dir = direction == 0 ? 1 : direction;
    _lastDirection = dir;
    _throwing = true;
    final top = widget.cards.first;
    // Faster flicks leave faster; never slower than a brisk exit.
    final ms = (260 - (velocity.abs() / 20)).clamp(160, 260).round();
    _animateTo(
      dir * _width * 1.4,
      _dy + 40,
      Duration(milliseconds: ms),
      Curves.easeOutCubic,
      then: () {
        _drag.value = Offset.zero;
        _throwing = false;
        widget.onReviewed(top);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = math.max(constraints.maxWidth, 1);
        // One more than is ever meant to be *seen* (`_maxBehind + 1`): the
        // extra card's `depth` (below) is clamped to the same value as the
        // one currently in the back slot, so at rest it sits exactly
        // stacked under it — invisible, not absent. A throw is what moves
        // depth continuously for every slot at once, so as the back card
        // rises out of that slot the queued one is revealed sitting right
        // there already, rather than snapping into existence once the
        // shrunk `cards` list makes it newly fall inside `take(...)`.
        final visible = widget.cards.take(_maxBehind + 2).toList();

        return Semantics(
          customSemanticsActions: widget.cards.isEmpty
              ? null
              : {
                  const CustomSemanticsAction(label: 'Mark as reviewed'): () =>
                      throwTop(),
                },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: _onStart,
            onHorizontalDragUpdate: _onUpdate,
            onHorizontalDragEnd: _onEnd,
            onHorizontalDragCancel: _onCancel,
            child: Stack(
              // Clip.none only at this outermost level, and only because the
              // *top* card (added last, below) needs to fly past these
              // bounds mid-throw. Everything behind it is wrapped in its own
              // ClipRect — no amount of scale/shift/rounding on a
              // background card can ever paint outside the deck's own box
              // and over the header or footer around it, which no longer
              // depends on getting the numbers exactly right.
              clipBehavior: Clip.none,
              children: [
                if (visible.length > 1)
                  ClipRect(
                    child: Stack(
                      children: [
                        // Back to front, so the nearer one paints last.
                        for (var i = visible.length - 1; i >= 1; i--)
                          _slot(context, visible[i], i),
                      ],
                    ),
                  ),
                if (visible.isNotEmpty) _slot(context, visible.first, 0),
              ],
            ),
          ),
        );
      },
    );
  }

  /// How far a background card sits from centre (px), at a resting integer
  /// depth. No rotation on a background card — on one this tall a pivot far
  /// enough below to feel like "a card swung from the wrist" turns even a
  /// couple of degrees into a wide, uneven-looking sweep; a plain shift
  /// reads as a clean, deliberate stack instead.
  static const _fanShift = 14.0;

  /// The fan side at a given depth, piecewise-linear between fixed points:
  /// 0 at depth 0 (dead centre — the exact resting position [_slot] renders
  /// once a card actually becomes `isTop`), then alternating ±1 at each
  /// integer depth after. This is *not* `cos(depth·π)` — that curve is +1
  /// at depth 0, not 0, so a card being promoted out of the "1-back" slot
  /// was animating toward the wrong place the entire time and only
  /// discovered that at the very last instant, when it actually becomes
  /// `isTop` and the transform switches branches outright: a hard snap from
  /// wherever `cos` had it to dead centre. Anchoring depth 0 at exactly 0
  /// here means the two branches agree at the one point where they meet, so
  /// there's nothing left to snap.
  static double _sideAt(double depth) {
    if (depth <= 0) return 0.0;
    if (depth <= 1) return depth;
    if (depth <= 2) return 1 - 2 * (depth - 1);
    if (depth <= 3) return -1 + 2 * (depth - 2);
    return 1.0;
  }

  /// Builds one slot. `cardBuilder`'s result — the expensive part, everything
  /// [ReviewCardContent] actually is — is built exactly once here and handed
  /// to [ValueListenableBuilder] as its `child`; Flutter passes that same
  /// object reference back on every rebuild the `_drag` notifier triggers,
  /// so the framework skips rebuilding it entirely and only the transform
  /// wrapping it (built fresh in `builder`, but cheap) actually redoes work
  /// on a drag/throw tick. See the class doc's performance note.
  Widget _slot(BuildContext context, Transaction tx, int index) {
    final isTop = index == 0;
    final content = Positioned.fill(
      child: widget.cardBuilder(context, tx, isTop),
    );

    return Positioned.fill(
      key: ValueKey(tx.id),
      child: ValueListenableBuilder<Offset>(
        valueListenable: _drag,
        builder: (context, drag, child) {
          final progress = (drag.dx.abs() / (_width * _commitFraction)).clamp(
            0.0,
            1.0,
          );
          // One unit of range beyond `_maxBehind`: the queued card (the one
          // held in reserve past what's ever meant to be *seen*) starts
          // there and its depth falls into the visible range as the pile
          // advances — see `opacity` below for why that's what makes it
          // slide into view instead of popping in once the shrunk `cards`
          // list makes it newly fall inside `take(...)`.
          final depth = isTop
              ? 0.0
              : (index - progress).clamp(0.0, _maxBehind + 1.0);
          final scale = 1 - 0.05 * depth;
          final lift = 8.0 * depth;
          // Side is a continuous function of *depth*, not of which card
          // happens to occupy a slot or where it sits in the list — see
          // `_sideAt`. That's what makes the fan predictable — "1-back" is
          // always the same side, "2-back" always the other, like a hand of
          // cards held with the current one in the middle — and what turns
          // "reveal the queued card" into a real slide: as its depth falls
          // from 3 toward 2, this carries it from the far side, through the
          // centre, to its resting spot on the near side, in the same
          // motion a card gets promoted by.
          final side = isTop ? 0.0 : _sideAt(depth);
          final shift = _fanShift * side;
          // The queued card must be genuinely hidden at rest, not just
          // wherever `side` happens to place it — at depth 3 that's the
          // *same* side as "1-back", which would flash into view on the
          // wrong side for an instant before swinging across. Fading it in
          // only once its depth actually crosses into the visible range
          // (`_maxBehind`) means it's invisible until it's already most of
          // the way to where it's meant to land.
          final opacity = 1.0 - (depth - _maxBehind).clamp(0.0, 1.0);

          final matrix = Matrix4.identity()
            ..translateByDouble(
              isTop ? drag.dx : shift,
              isTop ? drag.dy : lift,
              0,
              1,
            )
            // Only the actively dragged top card rotates — see `_fanShift`.
            ..rotateZ(isTop ? drag.dx / _width * 0.3 : 0.0)
            ..scaleByDouble(scale, scale, 1, 1);

          return Opacity(
            opacity: opacity,
            child: Transform(
              transform: matrix,
              // The top card pivots well below it, like a card swung from
              // the wrist, while it's the one being dragged; a background
              // card isn't dragged, so it scales from its own centre —
              // simple, symmetric, and (with the clip above) never a reason
              // to recompute how far a rotation would sweep it.
              alignment: isTop ? const Alignment(0, 2.2) : Alignment.center,
              child: IgnorePointer(
                ignoring: !isTop,
                child: Stack(
                  children: [
                    child!,
                    Positioned(
                      top: 20,
                      left: drag.dx > 0 ? 20 : null,
                      right: drag.dx > 0 ? null : 20,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: isTop ? progress : 0,
                          child: const _ReviewedStamp(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        child: content,
      ),
    );
  }
}

/// The stamp that fades in as a card is pulled away — the same word whichever
/// way it goes, because both directions mean the same thing.
class _ReviewedStamp extends StatelessWidget {
  const _ReviewedStamp();

  @override
  Widget build(BuildContext context) {
    final color = context.nc.positive;
    return Transform.rotate(
      angle: -0.12,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color, width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_rounded, size: 18, color: color),
            const SizedBox(width: 6),
            Text(
              'Reviewed',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
