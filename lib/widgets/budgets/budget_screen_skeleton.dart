import 'package:flutter/material.dart';
import '../../config/theme.dart';

/// First-load skeleton for the budgets screen — the established 900ms,
/// 0.3→0.7-opacity pulse over `borderLight`-filled boxes (see
/// `TransactionSkeleton`), shaped to the new header-card + sectioned-list
/// layout rather than the old two-flat-tiles version.
class BudgetScreenSkeleton extends StatefulWidget {
  const BudgetScreenSkeleton({super.key});

  @override
  State<BudgetScreenSkeleton> createState() => _BudgetScreenSkeletonState();
}

class _BudgetScreenSkeletonState extends State<BudgetScreenSkeleton>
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
    _opacity = Tween<double>(begin: 0.3, end: 0.7).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _box(double w, double h, {double radius = 8}) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: context.nc.borderLight,
      borderRadius: BorderRadius.circular(radius),
    ),
  );

  Widget _rowSkeleton({bool last = false}) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: _box(double.infinity, 13)),
                const SizedBox(width: 12),
                _box(64, 11),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const SizedBox(width: 52),
                Expanded(child: _box(double.infinity, 6, radius: 4)),
              ],
            ),
          ],
        ),
      ),
      if (!last)
        Divider(height: 1, indent: 68, endIndent: 16, color: context.nc.borderLight),
    ],
  );

  Widget _groupCard(int rows) => Container(
    decoration: BoxDecoration(
      color: context.nc.surface,
      borderRadius: BorderRadius.circular(20),
      boxShadow: NafiaShadows.card,
    ),
    child: Column(
      children: [for (var i = 0; i < rows; i++) _rowSkeleton(last: i == rows - 1)],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, _) => Opacity(
          opacity: _opacity.value,
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
            children: [
              Center(child: _box(150, 40, radius: 20)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: context.nc.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: NafiaShadows.card,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _box(160, 30, radius: 6),
                    const SizedBox(height: 8),
                    _box(200, 13),
                    const SizedBox(height: 18),
                    _box(double.infinity, 8, radius: 4),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(child: _box(double.infinity, 48, radius: 10)),
                        const SizedBox(width: 8),
                        Expanded(child: _box(double.infinity, 48, radius: 10)),
                        const SizedBox(width: 8),
                        Expanded(child: _box(double.infinity, 48, radius: 10)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _box(140, 12, radius: 6),
              const SizedBox(height: 10),
              _groupCard(2),
            ],
          ),
        ),
      ),
    );
  }
}
