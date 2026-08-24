import 'package:flutter/material.dart';
import '../config/theme.dart';

/// First-load skeleton list for [AccountsScreen] — matches [AccountCard]'s
/// shape so the swap-in doesn't jump. See `TransactionSkeleton` in
/// `transaction_skeletons.dart` for the reference pattern this follows.
class AccountSkeletonList extends StatelessWidget {
  const AccountSkeletonList({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 3,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (_, __) => const AccountCardSkeleton(),
    );
  }
}

class AccountCardSkeleton extends StatefulWidget {
  const AccountCardSkeleton({super.key});

  @override
  State<AccountCardSkeleton> createState() => _AccountCardSkeletonState();
}

class _AccountCardSkeletonState extends State<AccountCardSkeleton>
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

  Widget _block({
    required double width,
    required double height,
    double radius = 8,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: context.nc.borderLight,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: Container(
            decoration: BoxDecoration(
              color: context.nc.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: NafiaShadows.card,
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _block(width: 44, height: 44, radius: 13),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _block(width: 120, height: 15),
                          const SizedBox(height: 6),
                          _block(width: 90, height: 12),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(height: 1, color: context.nc.borderLight),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _block(width: 100, height: 12),
                        const SizedBox(height: 6),
                        _block(width: 130, height: 26),
                      ],
                    ),
                    _block(width: 64, height: 22, radius: 8),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
