import 'package:flutter/material.dart';

import '../../../config/theme.dart';

/// Loading placeholder for [SankeyChart], shown while the flow for the
/// selected month is being fetched. Mirrors the real chart's shape — the
/// INCOME/EXPENSES header row above a diagram of node bars connected by
/// ribbons, at the same default height — so swapping to the real chart
/// once data arrives doesn't reshuffle the layout the eye already settled
/// on. Painted in a single muted tone that pulses in opacity (900ms cycle),
/// matching the app's other skeletons (see `TransactionSkeleton`).
class SankeyChartSkeleton extends StatefulWidget {
  final double height;

  const SankeyChartSkeleton({super.key, this.height = 420});

  @override
  State<SankeyChartSkeleton> createState() => _SankeyChartSkeletonState();
}

class _SankeyChartSkeletonState extends State<SankeyChartSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.nc;
    final headerStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
      color: theme.textMuted,
    );

    return SizedBox(
      height: widget.height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('INCOME', style: headerStyle),
              Text('EXPENSES', style: headerStyle),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _opacity,
                builder: (context, _) => CustomPaint(
                  size: Size.infinite,
                  painter: _SankeySkeletonPainter(
                    color: theme.borderLight,
                    opacity: _opacity.value,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A representative (not data-driven) sankey shape: two income nodes
/// fanning into a single hub, which fans back out into five expense nodes —
/// the same three-column income -> hub -> category topology every real
/// flow uses (see `ReportsService.getFlow`), so the pulsing placeholder
/// already reads as "a cash-flow diagram is coming" rather than a generic
/// loading block.
class _SankeySkeletonPainter extends CustomPainter {
  final Color color;
  final double opacity;

  const _SankeySkeletonPainter({required this.color, required this.opacity});

  static const double _nodeThickness = 16;
  static const List<double> _incomeFractions = [0.62, 0.20];
  static const List<double> _expenseFractions = [0.30, 0.22, 0.14, 0.10, 0.08];
  static const double _gap = 0.02;

  List<Rect> _column(double x, double height, List<double> fractions) {
    final rects = <Rect>[];
    var cursor = 0.0;
    for (final f in fractions) {
      rects.add(Rect.fromLTWH(x, cursor * height, _nodeThickness, f * height));
      cursor += f + _gap;
    }
    return rects;
  }

  void _ribbon(Canvas canvas, Rect from, Rect to, Paint paint) {
    final midX = from.right + (to.left - from.right) / 2;
    final path = Path()
      ..moveTo(from.right, from.top)
      ..lineTo(from.right, from.bottom)
      ..cubicTo(midX, from.bottom, midX, to.bottom, to.left, to.bottom)
      ..lineTo(to.left, to.top)
      ..cubicTo(midX, to.top, midX, from.top, from.right, from.top)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final nodePaint = Paint()..color = color.withValues(alpha: opacity);
    final ribbonPaint = Paint()..color = color.withValues(alpha: opacity * 0.5);

    final midX = size.width / 2 - _nodeThickness / 2;
    final incomeNodes = _column(0, size.height, _incomeFractions);
    final hubNode = Rect.fromLTWH(
      midX,
      size.height * 0.04,
      _nodeThickness,
      size.height * 0.92,
    );
    final expenseNodes = _column(
      size.width - _nodeThickness,
      size.height,
      _expenseFractions,
    );

    final incomeTotal = _incomeFractions.reduce((a, b) => a + b);
    var hubCursor = hubNode.top;
    for (final node in incomeNodes) {
      final share =
          hubNode.height * (node.height / (incomeTotal * size.height));
      _ribbon(
        canvas,
        node,
        Rect.fromLTWH(hubNode.left, hubCursor, _nodeThickness, share),
        ribbonPaint,
      );
      hubCursor += share;
    }

    final expenseTotal = _expenseFractions.reduce((a, b) => a + b);
    hubCursor = hubNode.top;
    for (final node in expenseNodes) {
      final share =
          hubNode.height * (node.height / (expenseTotal * size.height));
      _ribbon(
        canvas,
        Rect.fromLTWH(hubNode.left, hubCursor, _nodeThickness, share),
        node,
        ribbonPaint,
      );
      hubCursor += share;
    }

    for (final rect in [...incomeNodes, hubNode, ...expenseNodes]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        nodePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SankeySkeletonPainter oldDelegate) =>
      oldDelegate.opacity != opacity || oldDelegate.color != color;
}
