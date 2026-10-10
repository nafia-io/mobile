import 'package:flutter/material.dart';
import '../../utils/currency_format.dart';
import '../../config/theme.dart';
import '../../models/budget.dart';
import '../../models/category.dart';
import '../../models/spending_series.dart';
import '../../utils/category_color.dart';
import '../../utils/category_icons.dart';
import '../amount_input.dart';
import '../confirmation_sheet.dart';

/// The create/edit sheet for a budget's monthly limit.
///
/// Previously this was duplicated verbatim between `budget_screen.dart` and
/// `category_detail_screen.dart` (the latter copy was also missing
/// `useRootNavigator: true`, so it opened on the branch navigator instead of
/// the root one) — this is the single extracted source both now share.
///
/// [onSubmit] and [onRemove] are injected callbacks rather than this widget
/// reaching into `budgetsProvider` itself, so a widget test can drive it
/// without HTTP — the same pattern `GoalSpendSheet` uses.
Future<void> showBudgetAmountSheet(
  BuildContext context, {
  required Category category,
  Budget? existing,
  CategorySeries? series,
  required ValueChanged<double> onSubmit,
  VoidCallback? onRemove,
  String? currencyCode,
  String? subcategoryName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _BudgetAmountSheetContent(
      category: category,
      existing: existing,
      series: series,
      onSubmit: onSubmit,
      onRemove: onRemove,
      currencyCode: currencyCode,
      subcategoryName: subcategoryName,
    ),
  );
}

class _BudgetAmountSheetContent extends StatefulWidget {
  final Category category;
  final Budget? existing;
  final CategorySeries? series;
  final ValueChanged<double> onSubmit;
  final VoidCallback? onRemove;
  final String? currencyCode;

  /// Set when budgeting one subcategory (usually filed in [category]). Its limit
  /// is its own: it counts every transaction with that subcategory, whichever
  /// category it is in, and is not bounded by the category's budget.
  final String? subcategoryName;

  const _BudgetAmountSheetContent({
    required this.category,
    this.existing,
    this.series,
    required this.onSubmit,
    this.onRemove,
    this.currencyCode,
    this.subcategoryName,
  });

  @override
  State<_BudgetAmountSheetContent> createState() =>
      _BudgetAmountSheetContentState();
}

class _BudgetAmountSheetContentState extends State<_BudgetAmountSheetContent> {
  late final TextEditingController _controller;
  double _amount = 0.0;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _amount = widget.existing?.monthlyLimit ?? 0.0;
    _controller = TextEditingController(
      text: _isEdit ? _amount.toStringAsFixed(0) : '',
    );
    _controller.addListener(_onChanged);
  }

  void _onChanged() {
    setState(() => _amount = double.tryParse(_controller.text) ?? 0.0);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  void _setAmount(double value) {
    _controller.text = value.toStringAsFixed(0);
  }

  /// What a subcategory budget counts — its own limit, independent of any category's.
  Widget? _scopeNote(BuildContext context) {
    final name = widget.subcategoryName;
    if (name == null) return null;
    const color = NafiaColors.brand;
    return Container(
      key: const ValueKey('budget-scope-note'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Counts every transaction filed under $name, whichever '
              'category it is in.',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: color,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Up to three suggestion chips so the field is never a blank box: last
  /// month's spend, a 3-month prior average, and a round number built from
  /// whichever of those (or the existing limit) is highest.
  List<(String, double)> get _suggestions {
    final series = widget.series;
    final out = <(String, double)>[];
    final fmt = currencyFormatFor(widget.currencyCode, decimalDigits: 0);

    final lastMonth = series?.previousMonthSpend ?? 0.0;
    if (lastMonth > 0) {
      out.add(('Last month ${fmt.format(lastMonth)}', lastMonth));
    }

    final avg = series?.averageOfPriorMonths(3) ?? 0.0;
    if (avg > 0) {
      out.add(('3-mo avg ${fmt.format(avg)}', avg));
    }

    final base = [
      lastMonth,
      avg,
      widget.existing?.monthlyLimit ?? 0.0,
    ].reduce((a, b) => a > b ? a : b);
    if (base > 0) {
      const roundStep = 50.0;
      final rounded = (base / roundStep).ceil() * roundStep;
      out.add(('Round ${fmt.format(rounded)}', rounded));
    }

    return out;
  }

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(widget.category.color, NafiaColors.brand);
    final icon = iconForSlug(widget.category.icon);
    final suggestions = _suggestions;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              const SizedBox(height: 22),
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isEdit ? 'EDIT BUDGET' : 'SET BUDGET',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textMuted,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subcategoryName ?? widget.category.name,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: context.nc.textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                      if (widget.subcategoryName != null)
                        Text(
                          'usually in ${widget.category.name}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textMuted,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Text(
                'Monthly limit',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              AmountInput(
                controller: _controller,
                currencyCode: widget.currencyCode ?? kDefaultCurrency,
                autofocus: true,
                accent: color,
              ),
              if (_scopeNote(context) case final note?) ...[
                const SizedBox(height: 10),
                note,
              ],
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in suggestions)
                      _SuggestionChip(
                        label: s.$1,
                        onTap: () => _setAmount(s.$2),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _amount > 0
                      ? () {
                          widget.onSubmit(_amount);
                          Navigator.pop(context);
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NafiaColors.brand,
                    disabledBackgroundColor: context.nc.muted,
                    foregroundColor: Colors.white,
                    disabledForegroundColor: context.nc.textMuted,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    _isEdit ? 'Save Changes' : 'Set Budget',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (_isEdit && widget.onRemove != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final confirmed = await showConfirmationSheet(
                      context,
                      title: 'Remove Budget',
                      body:
                          'This will remove the budget from this month onwards.',
                      confirmLabel: 'Remove',
                      destructive: true,
                    );
                    if (confirmed == true) {
                      if (context.mounted) Navigator.pop(context);
                      widget.onRemove!();
                    }
                  },
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Remove Budget'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.nc.negative,
                    side: BorderSide(color: context.nc.negative),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SuggestionChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.nc.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: context.nc.textSecondary,
          ),
        ),
      ),
    );
  }
}
