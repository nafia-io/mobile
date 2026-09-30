import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Sizes an 800x800-viewBox illustration within the available space and
/// hands sibling overlays (callout labels, big numbers) an [anchor] mapper
/// so they can be positioned against specific points in that illustration's
/// own coordinate system, rather than guessing screen-space offsets.
class IllustrationCanvas extends StatelessWidget {
  const IllustrationCanvas({
    super.key,
    required this.asset,
    required this.overlays,
    this.widthFactor = 0.88,
    this.verticalBias = 0,
  });

  final String asset;
  final double widthFactor;

  /// -1 pulls the illustration toward the top of the available space,
  /// 1 pulls it toward the bottom, 0 centers it.
  final double verticalBias;

  final List<Widget> Function(Offset Function(double svgX, double svgY) anchor)
  overlays;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = (constraints.maxWidth * widthFactor).clamp(
          0.0,
          constraints.maxHeight,
        );
        final left = (constraints.maxWidth - size) / 2;
        final top = ((constraints.maxHeight - size) / 2) * (1 + verticalBias);
        Offset anchor(double x, double y) =>
            Offset(left + x / 800 * size, top + y / 800 * size);
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: size,
              height: size,
              child: SvgPicture.asset(asset, fit: BoxFit.contain),
            ),
            ...overlays(anchor),
          ],
        );
      },
    );
  }
}
