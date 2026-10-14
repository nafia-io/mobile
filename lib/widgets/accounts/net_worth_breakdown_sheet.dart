import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/net_worth_breakdown.dart';
import '../../providers/net_worth_breakdown_provider.dart';
import '../../utils/category_color.dart';
import '../../utils/currency_format.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Home's tappable net-worth hero opens this — every account and manual
/// asset that feeds the headline figure, grouped and subtotalled the same
/// way as [NetWorthBreakdownService] on the backend (Cash, Investments,
/// Assets, Credit cards, Loans, Other), so the total here can never disagree
/// with the hero it explains.
Future<void> showNetWorthBreakdownSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _NetWorthBreakdownSheet(),
  );
}

class _NetWorthBreakdownSheet extends ConsumerWidget {
  const _NetWorthBreakdownSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(netWorthBreakdownProvider);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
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
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Net worth breakdown',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: async.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => Padding(
                  padding: const EdgeInsets.fromLTRB(24, 40, 24, 40),
                  child: Text(
                    "Couldn't load your net worth breakdown.",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: context.nc.textMuted),
                  ),
                ),
                data: (breakdown) => _Breakdown(breakdown: breakdown),
              ),
            ),
            SizedBox(height: MediaQuery.paddingOf(context).bottom > 0 ? 8 : 16),
          ],
        ),
      ),
    );
  }
}

class _Breakdown extends StatelessWidget {
  final NetWorthBreakdown breakdown;
  const _Breakdown({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    final groups = breakdown.groups;
    return ListView.builder(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      itemCount: groups.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _TotalRow(breakdown: breakdown),
          );
        }
        if (i == groups.length + 1) {
          final hasAmanah = groups.any((g) => g.key == 'AMANAH');
          return Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (breakdown.incomplete)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      'Some balances couldn\'t be converted to ${breakdown.currency} and are excluded above.',
                      style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                    ),
                  ),
                Text(
                  hasAmanah
                      ? 'Amanah is managed in Deen. Balances in other currencies '
                            'are converted at today’s rate.'
                      : 'Balances in other currencies are converted at today’s rate.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: context.nc.textMuted,
                  ),
                ),
              ],
            ),
          );
        }
        return _GroupSection(group: groups[i - 1]);
      },
    );
  }
}

class _TotalRow extends StatelessWidget {
  final NetWorthBreakdown breakdown;
  const _TotalRow({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          breakdown.incomplete
              ? '—'
              : formatAmount(breakdown.netWorth, breakdown.currency),
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: context.nc.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        _CompositionBar(
          bank: breakdown.bankSubtotal,
          assets: breakdown.manualAssetSubtotal,
          liabilities: breakdown.liabilities,
          amanah: breakdown.amanah.abs(),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            _MiniTotal(
              label: 'Bank accounts',
              value: breakdown.bankSubtotal,
              currency: breakdown.currency,
              color: context.nc.positive,
            ),
            _MiniTotal(
              label: 'Liabilities',
              value: breakdown.liabilities,
              currency: breakdown.currency,
              color: context.nc.negative,
            ),
            _MiniTotal(
              label: 'Assets',
              value: breakdown.manualAssetSubtotal,
              currency: breakdown.currency,
              color: NafiaColors.gold,
            ),
            _MiniTotal(
              label: 'Amanah',
              value: breakdown.amanah,
              currency: breakdown.currency,
              color: NafiaColors.brandViolet,
            ),
          ],
        ),
      ],
    );
  }
}

/// A stacked proportion bar under the headline figure — Bank accounts, Assets,
/// Liabilities and Amanah as shares of their combined size (Amanah by its
/// magnitude, whichever way it nets), so the total's composition reads at a
/// glance instead of requiring the reader to compare four separate numbers
/// below it.
class _CompositionBar extends StatelessWidget {
  final double bank;
  final double assets;
  final double liabilities;
  final double amanah;
  const _CompositionBar({
    required this.bank,
    required this.assets,
    required this.liabilities,
    required this.amanah,
  });

  @override
  Widget build(BuildContext context) {
    final total = bank + assets + liabilities + amanah;
    if (total <= 0) return const SizedBox.shrink();

    Widget segment(double value, Color color) {
      if (value <= 0) return const SizedBox.shrink();
      final flex = (value / total * 1000).round().clamp(1, 1000);
      return Expanded(
        flex: flex,
        child: Container(color: color),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 10,
        child: Row(
          children: [
            segment(bank, context.nc.positive),
            segment(assets, NafiaColors.gold),
            segment(amanah, NafiaColors.brandViolet),
            segment(liabilities, context.nc.negative),
          ],
        ),
      ),
    );
  }
}

class _MiniTotal extends StatelessWidget {
  final String label;
  final double value;
  final String currency;
  final Color color;
  const _MiniTotal({
    required this.label,
    required this.value,
    required this.currency,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: context.nc.textMuted),
        ),
        const SizedBox(width: 6),
        Text(
          formatAmount(value, currency),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: context.nc.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// The icon + color a group's key renders with — CASH/INVESTMENT/OTHER read
/// as "cash-like", MANUAL_ASSET gets the same gold used for the Assets mini-
/// stat everywhere else, AMANAH the violet of its own tile (it can add or
/// subtract, so its rows carry their own sign), and the two liability groups
/// read as warm/red so a glance at the icon alone already hints whether a
/// group adds or subtracts from net worth.
({IconData icon, Color color}) _groupVisual(String key) => switch (key) {
  'CASH' => (
    icon: Icons.account_balance_rounded,
    color: const Color(0xFF2563EB),
  ),
  'INVESTMENT' => (
    icon: Icons.trending_up_rounded,
    color: NafiaColors.brandViolet,
  ),
  'MANUAL_ASSET' => (
    icon: Icons.workspace_premium_rounded,
    color: NafiaColors.gold,
  ),
  'AMANAH' => (
    icon: Icons.handshake_rounded,
    color: NafiaColors.brandViolet,
  ),
  'CREDIT' => (icon: Icons.credit_card_rounded, color: NafiaColors.negative),
  'LOAN' => (icon: Icons.request_quote_rounded, color: NafiaColors.warning),
  _ => (icon: Icons.inventory_2_rounded, color: const Color(0xFF78716C)),
};

class _GroupSection extends StatelessWidget {
  final NetWorthBreakdownGroup group;
  const _GroupSection({required this.group});

  @override
  Widget build(BuildContext context) {
    final visual = _groupVisual(group.key);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: tintFor(visual.color, isDark: isDark),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(visual.icon, size: 15, color: visual.color),
              ),
              Expanded(
                child: Text(
                  group.label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: context.nc.textMuted,
                  ),
                ),
              ),
              Text(
                group.incomplete
                    ? '—'
                    : formatAmount(
                        group.subtotal,
                        group.items.isNotEmpty
                            ? group.items.first.currency
                            : '',
                      ),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: context.nc.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: context.nc.muted,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                for (var i = 0; i < group.items.length; i++) ...[
                  _ItemRow(
                    item: group.items[i],
                    icon: visual.icon,
                    accentColor: visual.color,
                  ),
                  if (i < group.items.length - 1)
                    Divider(
                      height: 1,
                      indent: 14,
                      endIndent: 14,
                      color: context.nc.border,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final NetWorthBreakdownItem item;
  final IconData icon;
  final Color accentColor;
  const _ItemRow({
    required this.item,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tintFor(accentColor, isDark: isDark),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 17, color: accentColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textPrimary,
                  ),
                ),
                if (item.subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle!,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.nc.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Text(
            formatAmount(item.amount, item.currency),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: item.isLiability
                  ? context.nc.negative
                  : context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
