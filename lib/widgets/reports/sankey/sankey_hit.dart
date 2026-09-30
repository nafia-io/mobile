import 'sankey_model.dart';

/// Where [link]'s ribbon is at horizontal position [x], as its top and bottom edges — or null when
/// [x] is outside the ribbon (before [sourceX] or after [targetX]) or it has no length.
///
/// The ribbon is a pair of cubic Béziers whose control points sit halfway across (the painter's
/// own path). That curve is **not** linear in x: a quarter of the way along it has barely left the
/// source band — on a steep ribbon a straight line between the ends is tens of pixels away, which
/// used to make tapping a ribbon miss it, or land on its neighbour. So this solves the curve: find
/// the parameter whose x is [x] (x is monotonic in it, so bisection), then read both edges' y there.
({double top, double bottom})? sankeyLinkBandAt(
  SankeyLink link,
  double x,
  double sourceX,
  double targetX,
) {
  if (targetX - sourceX <= 1e-9 || x < sourceX || x > targetX) return null;
  final mid = (sourceX + targetX) / 2;

  double bezier(double p0, double p1, double p2, double p3, double t) {
    final u = 1 - t;
    return p0 * u * u * u +
        3 * p1 * u * u * t +
        3 * p2 * u * t * t +
        p3 * t * t * t;
  }

  var lo = 0.0;
  var hi = 1.0;
  for (var i = 0; i < 40; i++) {
    final t = (lo + hi) / 2;
    if (bezier(sourceX, mid, mid, targetX, t) < x) {
      lo = t;
    } else {
      hi = t;
    }
  }
  final t = (lo + hi) / 2;
  return (
    top: bezier(
      link.sourceTop,
      link.sourceTop,
      link.targetTop,
      link.targetTop,
      t,
    ),
    bottom: bezier(
      link.sourceBottom,
      link.sourceBottom,
      link.targetBottom,
      link.targetBottom,
      t,
    ),
  );
}
