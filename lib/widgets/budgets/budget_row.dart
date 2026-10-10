import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../utils/currency_format.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../models/spending_series.dart';
import '../../utils/budget_status.dart';
import '../../utils/month_pace.dart';
import '../categories/category_chip.dart';
import 'budget_progress_bar.dart';

/// A single budgeted category row — the budgets screen's main list item.
///
/// Inverts the emphasis of the old `SpendingItemCard`: the primary figure is
/// "$X left"/"$Y over" (status-colored), not the raw spent/limit pair, since
/// a limit only becomes a decision once it's framed as what's left. The
/// spent/limit pair is demoted to a muted mono sub-line.
class BudgetRow extends StatelessWidget {
  final Category category;
  final double spent;
  final double limit;
  final BudgetStatus status;
  final MonthPace pace;

  /// Multi-month trend for this category, when available — renders a small
  /// sparkline plus a "avg $X/mo" readout beneath the progress bar. Omitted
  /// entirely (rather than shown empty) when there isn't enough history yet.
  final CategorySeries? series;

  final VoidCallback onTap;

  /// Long-press opens the edit-amount sheet directly, without a second
  /// navigation through the detail screen.
  final VoidCallback? onLongPress;

  /// The user's reporting currency — spent is converted into it server-side, and
  /// the limit is denominated in it.
  ///
  /// One code for both is safe because changing the reporting currency rewrites
  /// every budget row's limit in the same transaction that moves the currency, so
  /// they cannot drift apart (see CurrencyMigrationService). That is also what makes
  /// `limit - spent` meaningful — subtracting across currencies would not be.
  final String? currencyCode;

  /// True when [spent] is missing an amount the server couldn't convert — the
  /// row shows "—" for spent / remaining and a neutral (unfilled) progress bar.
  final bool spentIncomplete;

  /// Leads the row instead of the category's name (a subcategory budget).
  final String? title;

  /// A muted line under the title ("Subcategory · in Transportation").
  final String? subtitle;

  /// The subcategory budgets inside this category's, as [BudgetSubRow]s.
  final List<Widget> children;

  /// Offers to budget one of this category's subcategories.
  final VoidCallback? onAddSubcategory;

  const BudgetRow({
    super.key,
    required this.category,
    required this.spent,
    required this.limit,
    required this.status,
    required this.pace,
    this.series,
    required this.onTap,
    this.onLongPress,
    this.currencyCode,
    this.spentIncomplete = false,
    this.title,
    this.subtitle,
    this.children = const [],
    this.onAddSubcategory,
  });

  @override
  Widget build(BuildContext context) {
    final remaining = limit - spent;
    final over = remaining < 0;
    final color = spentIncomplete
        ? context.nc.textSecondary
        : colorForBudgetStatus(context, status);
    final currFmt = currencyFormatFor(currencyCode, decimalDigits: 0);
    final sym = currencySymbolFor(currencyCode);
    const avatarIndent =
        52.0; // 40px avatar + 12px gap, so bars line up under the name.

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CategoryIconAvatar(category: category, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title ?? category.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textPrimary,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.nc.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        spentIncomplete
                            ? '$sym— left'
                            : over
                            ? '${currFmt.format(-remaining)} over'
                            : '${currFmt.format(remaining)} left',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        spentIncomplete
                            ? '$sym— / ${currFmt.format(limit)}'
                            : '${currFmt.format(spent)} / ${currFmt.format(limit)}',
                        style: GoogleFonts.dmMono(
                          fontSize: 11,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: context.nc.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(left: avatarIndent),
                child: spentIncomplete
                    ? Container(
                        height: 6,
                        decoration: BoxDecoration(
                          color: context.nc.muted,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      )
                    : BudgetProgressBar(
                        spent: spent,
                        limit: limit,
                        pace: pace,
                        height: 6,
                      ),
              ),
              if (series != null && series!.byMonth.length > 1) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(left: avatarIndent),
                  child: Row(
                    children: [
                      Expanded(
                        child: _MiniSparkline(
                          values: series!.byMonth,
                          color: NafiaColors.brand,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'avg ${currFmt.format(series!.averageOfPriorMonths(3))}/mo',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (children.isNotEmpty) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(left: avatarIndent),
                  child: Column(
                    children: [
                      for (var i = 0; i < children.length; i++) ...[
                        if (i > 0) const SizedBox(height: 4),
                        children[i],
                      ],
                    ],
                  ),
                ),
              ],
              if (onAddSubcategory != null)
                Padding(
                  padding: const EdgeInsets.only(left: avatarIndent - 8),
                  child: TextButton.icon(
                    key: ValueKey('budget-add-subcategory-${category.id}'),
                    onPressed: onAddSubcategory,
                    style: TextButton.styleFrom(
                      foregroundColor: NafiaColors.brand,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Budget a subcategory'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One subcategory budget inside its category's row: a thin accent rule in the
/// category's colour, the name, what is left and a slim bar. Tapping edits it.
class BudgetSubRow extends StatelessWidget {
  final String name;
  final Color color;
  final double spent;
  final double limit;
  final BudgetStatus status;
  final String? currencyCode;
  final bool spentIncomplete;
  final VoidCallback onTap;

  const BudgetSubRow({
    super.key,
    required this.name,
    required this.color,
    required this.spent,
    required this.limit,
    required this.status,
    required this.onTap,
    this.currencyCode,
    this.spentIncomplete = false,
  });

  @override
  Widget build(BuildContext context) {
    final remaining = limit - spent;
    final statusColor = spentIncomplete
        ? context.nc.textSecondary
        : colorForBudgetStatus(context, status);
    final fmt = currencyFormatFor(currencyCode, decimalDigits: 0);
    final sym = currencySymbolFor(currencyCode);
    final fraction = limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 2,
                    height: 14,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    spentIncomplete
                        ? '$sym— left'
                        : remaining < 0
                        ? '${fmt.format(-remaining)} over'
                        : '${fmt.format(remaining)} left',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    spentIncomplete
                        ? '$sym— / ${fmt.format(limit)}'
                        : '${fmt.format(spent)} / ${fmt.format(limit)}',
                    style: GoogleFonts.dmMono(
                      fontSize: 11,
                      color: context.nc.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: SizedBox(
                    height: 4,
                    width: double.infinity,
                    child: Stack(
                      children: [
                        Container(color: context.nc.muted),
                        if (!spentIncomplete)
                          FractionallySizedBox(
                            widthFactor: fraction,
                            child: Container(color: statusColor),
                          ),
                      ],
                    ),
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

/// A tiny hand-rolled bar-row trend, deliberately not fl_chart — matches the
/// existing hand-rolled precedent (the allocation bar in
/// `widgets/reports/charts/allocation_section.dart`) rather than instantiating a real
/// chart per recycled list row.
class _MiniSparkline extends StatelessWidget {
  final List<double> values;
  final Color color;

  const _MiniSparkline({required this.values, required this.color});

  @override
  Widget build(BuildContext context) {
    final maxValue = values.fold(0.0, (m, v) => v > m ? v : m);

    return SizedBox(
      height: 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              child: Container(
                height: maxValue > 0
                    ? (values[i] / maxValue * 18).clamp(2.0, 18.0)
                    : 2.0,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
