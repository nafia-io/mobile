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
///
/// Undo puts a card back: when a card appears on top that wasn't in the pile,
/// it flies back in from the side it last left by.
class ReviewCardDeck extends StatefulWidget {
  final List<Transaction> cards;
  final Widget Function(BuildContext context, Transaction tx, bool isTop) cardBuilder;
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

class ReviewCardDeckState extends State<ReviewCardDeck> with SingleTickerProviderStateMixin {
  /// How far (as a fraction of the width) a card must travel to be thrown.
  static const _commitFraction = 0.32;
  static const _commitVelocity = 900.0;

  /// Cards drawn behind the top one. More than two reads as clutter.
  static const _maxBehind = 2;

  late final AnimationController _anim = AnimationController(vsync: this);
  double _dx = 0;
  double _dy = 0;
  double _width = 1;
  bool _throwing = false;
  int _lastDirection = 1;
  int _token = 0;
  bool _crossedThreshold = false;

  @override
  void dispose() {
    _anim.dispose();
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
      _dx = _lastDirection * _width * 1.25;
      _dy = -24;
      _animateTo(0, 0, const Duration(milliseconds: 380), Curves.easeOutCubic);
    } else if (!_throwing && (_dx != 0 || _dy != 0)) {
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

  void _animateTo(double x, double y, Duration duration, Curve curve, {VoidCallback? then}) {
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
      setState(() {
        _dx = fromX + (x - fromX) * t;
        _dy = fromY + (y - fromY) * t;
      });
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
    setState(() {
      _dx += d.delta.dx;
      _dy += d.delta.dy * 0.35;
    });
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
        setState(() {
          _dx = 0;
          _dy = 0;
          _throwing = false;
        });
        widget.onReviewed(top);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = math.max(constraints.maxWidth, 1);
        final progress = (_dx.abs() / (_width * _commitFraction)).clamp(0.0, 1.0);
        final visible = widget.cards.take(_maxBehind + 1).toList();

        return Semantics(
          customSemanticsActions: widget.cards.isEmpty
              ? null
              : {const CustomSemanticsAction(label: 'Mark as reviewed'): () => throwTop()},
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: _onStart,
            onHorizontalDragUpdate: _onUpdate,
            onHorizontalDragEnd: _onEnd,
            onHorizontalDragCancel: _onCancel,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Back to front, so the top card paints last.
                for (var i = visible.length - 1; i >= 0; i--)
                  _slot(context, visible[i], i, progress),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _slot(BuildContext context, Transaction tx, int index, double progress) {
    final isTop = index == 0;
    final depth = isTop ? 0.0 : (index - progress).clamp(0.0, _maxBehind.toDouble());
    final scale = 1 - 0.045 * depth;
    final lift = 16.0 * depth;
    // A slight alternating fan, so the pile reads as stacked paper.
    final tilt = isTop ? _dx / _width * 0.3 : (index.isOdd ? 1 : -1) * 0.012 * depth;

    final matrix = Matrix4.identity()
      ..translateByDouble(isTop ? _dx : 0, isTop ? _dy : lift, 0, 1)
      ..rotateZ(tilt)
      ..scaleByDouble(scale, scale, 1, 1);

    return Positioned.fill(
      key: ValueKey(tx.id),
      child: Transform(
        transform: matrix,
        // Pivot well below the card, like a card swung from the wrist.
        alignment: const Alignment(0, 2.2),
        child: IgnorePointer(
          ignoring: !isTop,
          child: Stack(
            children: [
              Positioned.fill(child: widget.cardBuilder(context, tx, isTop)),
              Positioned(
                top: 20,
                left: _dx > 0 ? 20 : null,
                right: _dx > 0 ? null : 20,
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
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color, letterSpacing: 0.4),
            ),
          ],
        ),
      ),
    );
  }
}
