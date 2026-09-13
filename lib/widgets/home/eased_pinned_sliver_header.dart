import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A pinned header sliver — the same shape as `SliverPersistentHeader(pinned:
/// true)` — except the relationship between raw scroll distance and how much
/// the header has collapsed follows [curve] instead of tracking the finger
/// 1:1.
///
/// This exists because [SliverPersistentHeaderDelegate.build] is always
/// invoked with the *actual* shrinkOffset by every built-in
/// [SliverPersistentHeader] variant, and all three render implementations
/// compute their sliver geometry directly from `constraints.scrollOffset` —
/// there is no hook to intercept it. On the home screen, the beige body
/// panel's on-screen position *is* this header's collapse extent (see
/// `HomeHeaderSliverDelegate` in home_widgets.dart), so easing the panel's
/// rise means easing the sliver's own geometry, not just what the delegate
/// happens to draw inside it.
///
/// The glue that rebuilds the delegate's widget during layout
/// (`SliverPersistentHeader`'s own `_SliverPersistentHeaderElement`) is
/// private to Flutter's sliver_persistent_header.dart, so this reimplements
/// the same three-piece shape (widget / element / render object) rather than
/// subclassing it. [_RenderEasedPinnedSliverHeader] extends the *public*
/// abstract `RenderSliverPersistentHeader`, which already implements
/// painting, hit-testing and the paint transform generically — only
/// [RenderSliverPersistentHeader.performLayout] needs a body here, mirrored
/// from `RenderSliverPinnedPersistentHeader.performLayout` with one change:
/// shrinkOffset is run through [curve] before it reaches both
/// [RenderSliverPersistentHeader.layoutChild] and the geometry calculation,
/// so the delegate's widget and the sliver's own paint extent can never
/// disagree about how far collapsed the header is (no overflow, no gap).
///
/// [curve] must stay within `[0, 1]` for inputs in `[0, 1]` — an overshooting
/// curve (`Curves.elasticOut`, `...Back`, `...bounce`) would ask the child
/// for a box taller than the header's own declared `maxExtent`. Stick to a
/// standard ease family curve (`easeIn`, `easeOut`, `easeInOutCubic`, ...).
class EasedPinnedSliverHeader extends RenderObjectWidget {
  const EasedPinnedSliverHeader({
    super.key,
    required this.delegate,
    required this.curve,
  });

  final SliverPersistentHeaderDelegate delegate;
  final Curve curve;

  @override
  RenderObjectElement createElement() => _EasedPinnedSliverHeaderElement(this);

  @override
  RenderSliverPersistentHeader createRenderObject(BuildContext context) {
    return _RenderEasedPinnedSliverHeader(curve: curve);
  }

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderEasedPinnedSliverHeader).curve = curve;
  }
}

class _EasedPinnedSliverHeaderElement extends RenderObjectElement {
  _EasedPinnedSliverHeaderElement(EasedPinnedSliverHeader super.widget);

  @override
  EasedPinnedSliverHeader get widget => super.widget as EasedPinnedSliverHeader;

  @override
  _RenderEasedPinnedSliverHeader get renderObject =>
      super.renderObject as _RenderEasedPinnedSliverHeader;

  Element? _child;

  @override
  void mount(Element? parent, Object? newSlot) {
    super.mount(parent, newSlot);
    renderObject._element = this;
  }

  @override
  void unmount() {
    renderObject._element = null;
    super.unmount();
  }

  @override
  void update(EasedPinnedSliverHeader newWidget) {
    final SliverPersistentHeaderDelegate oldDelegate = widget.delegate;
    super.update(newWidget);
    final SliverPersistentHeaderDelegate newDelegate = newWidget.delegate;
    if (newDelegate != oldDelegate &&
        (newDelegate.runtimeType != oldDelegate.runtimeType ||
            newDelegate.shouldRebuild(oldDelegate))) {
      _rebuild(renderObject.lastShrinkOffset, renderObject.lastOverlapsContent);
      renderObject.markNeedsLayout();
    }
  }

  @override
  void performRebuild() {
    super.performRebuild();
    renderObject.markNeedsLayout();
  }

  void _rebuild(double shrinkOffset, bool overlapsContent) {
    owner!.buildScope(this, () {
      final Widget built = widget.delegate.build(this, shrinkOffset, overlapsContent);
      _child = updateChild(_child, built, null);
    });
  }

  @override
  void forgetChild(Element child) {
    assert(child == _child);
    _child = null;
    super.forgetChild(child);
  }

  @override
  void insertRenderObjectChild(covariant RenderBox child, Object? slot) {
    renderObject.child = child;
  }

  @override
  void moveRenderObjectChild(
    covariant RenderObject child,
    Object? oldSlot,
    Object? newSlot,
  ) {
    assert(false);
  }

  @override
  void removeRenderObjectChild(covariant RenderObject child, Object? slot) {
    renderObject.child = null;
  }

  @override
  void visitChildren(ElementVisitor visitor) {
    if (_child != null) visitor(_child!);
  }
}

double _clampD(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

class _RenderEasedPinnedSliverHeader extends RenderSliverPersistentHeader {
  _RenderEasedPinnedSliverHeader({required Curve curve}) : _curve = curve;

  _EasedPinnedSliverHeaderElement? _element;

  Curve _curve;
  set curve(Curve value) {
    if (value == _curve) return;
    _curve = value;
    markNeedsLayout();
  }

  @override
  double get minExtent => _element!.widget.delegate.minExtent;

  @override
  double get maxExtent => _element!.widget.delegate.maxExtent;

  @override
  void updateChild(double shrinkOffset, bool overlapsContent) {
    _element!._rebuild(shrinkOffset, overlapsContent);
  }

  @override
  double childMainAxisPosition(RenderBox child) => 0.0;

  @override
  void performLayout() {
    final SliverConstraints constraints = this.constraints;
    final double maxExtent = this.maxExtent;
    final double minExtent = this.minExtent;
    final double range = math.max(0.0, maxExtent - minExtent);

    // Raw linear progress through the collapsible range, then eased —
    // clamped defensively to [0, range] regardless of curve shape, so an
    // overshooting curve could never ask the child for more than maxExtent.
    final double linearT = range > 0 ? _clampD(constraints.scrollOffset / range, 0.0, 1.0) : 0.0;
    final double easedShrink = _clampD(range * _curve.transform(linearT), 0.0, range);

    final bool overlapsContent = constraints.overlap > 0.0;
    layoutChild(easedShrink, maxExtent, overlapsContent: overlapsContent);

    final double effectiveRemainingPaintExtent = math.max(
      0.0,
      constraints.remainingPaintExtent - constraints.overlap,
    );
    final double layoutExtent = _clampD(
      maxExtent - easedShrink,
      0.0,
      effectiveRemainingPaintExtent,
    );
    geometry = SliverGeometry(
      scrollExtent: maxExtent,
      paintOrigin: constraints.overlap,
      paintExtent: math.min(childExtent, effectiveRemainingPaintExtent),
      layoutExtent: layoutExtent,
      maxPaintExtent: maxExtent,
      maxScrollObstructionExtent: minExtent,
      cacheExtent: layoutExtent > 0.0 ? -constraints.cacheOrigin + layoutExtent : layoutExtent,
      hasVisualOverflow: true,
    );
  }
}
