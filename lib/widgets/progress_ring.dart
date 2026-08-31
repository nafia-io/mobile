import 'package:flutter/material.dart';
import '../config/theme.dart';

/// A ring with a centered label — built from two stacked
/// [CircularProgressIndicator]s (a full-circle muted track, then the actual
/// value arc) rather than a custom painter, since Flutter's determinate
/// indicator already draws exactly this. Shared by the Home budgets bento
/// tile and the budgets screen header.
class ProgressRing extends StatelessWidget {
  final double value;
  final double size;
  final double strokeWidth;
  final Color color;
  final String label;
  final double labelFontSize;

  const ProgressRing({
    super.key,
    required this.value,
    required this.size,
    required this.strokeWidth,
    required this.color,
    required this.label,
    this.labelFontSize = 0,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: 1,
              strokeWidth: strokeWidth,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation(context.nc.muted),
            ),
          ),
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: value.clamp(0.0, 1.0),
              strokeWidth: strokeWidth,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation(color),
              strokeCap: StrokeCap.round,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: labelFontSize > 0 ? labelFontSize : size * 0.24,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
