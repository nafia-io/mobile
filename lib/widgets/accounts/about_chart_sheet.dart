import 'package:flutter/material.dart';

import '../../config/theme.dart';

/// "About this chart" — what the net worth card's (i) opens on the Accounts
/// screen. It explains the picture rather than just footnoting it: what the
/// dashed part is, what the two views are, what is counted, and — only when it
/// applies — that foreign balances are converted at today's rate.
///
/// A plain [showModalBottomSheet] in the shape every other sheet here takes
/// (handle, title, content, a quiet "Got it"), scrollable inside a height cap so
/// the four points never overflow a short phone at a large text size.
Future<void> showAboutChartSheet(
  BuildContext context, {
  required bool showEstimated,
  required bool showFx,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (sheetContext) => _AboutChartSheet(
      showEstimated: showEstimated,
      showFx: showFx,
    ),
  );
}

class _AboutChartSheet extends StatelessWidget {
  final bool showEstimated;
  final bool showFx;
  const _AboutChartSheet({required this.showEstimated, required this.showFx});

  @override
  Widget build(BuildContext context) {
    final points = <_Point>[
      if (showEstimated)
        _Point(
          icon: Icons.more_horiz_rounded,
          color: NafiaColors.brand,
          title: 'Dashed means estimated',
          body:
              'We only know an account’s exact daily balance from the day it’s '
              'connected, so earlier days are worked back from your '
              'transactions. The solid line is recorded balances.',
        ),
      const _Point(
        icon: Icons.swap_vert_rounded,
        color: NafiaColors.brandViolet,
        title: 'Two views',
        body:
            'Net worth is what you have minus what you owe. “Assets & debt” '
            'draws both sides, so you can see which one is moving.',
      ),
      if (showFx)
        const _Point(
          icon: Icons.public_rounded,
          color: Color(0xFF0D9488),
          title: 'Other currencies',
          body:
              'Every point is converted at today’s rate, so past days can '
              'shift slightly as rates move. Each account still shows its own '
              'exact balance.',
        ),
      const _Point(
        icon: Icons.history_rounded,
        color: NafiaColors.gold,
        title: 'What’s included',
        body:
            'Linked accounts, assets you added, and your open Amanah — money '
            'you owe or are owed.',
      ),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight:
            MediaQuery.sizeOf(context).height -
            MediaQuery.paddingOf(context).top -
            32,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'About this chart',
                style: NafiaNumberText.style(
                  fontSize: 21,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                children: [for (final p in points) _PointRow(point: p)],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    backgroundColor: context.nc.muted,
                    foregroundColor: context.nc.textPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Got it',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Point {
  final IconData icon;
  final Color color;
  final String title;
  final String body;
  const _Point({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
  });
}

class _PointRow extends StatelessWidget {
  final _Point point;
  const _PointRow({required this.point});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: point.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: Icon(point.icon, size: 20, color: point.color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  point.title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  point.body,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: context.nc.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
