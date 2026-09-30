import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../providers/monthly_summary_provider.dart';

void showMonthPicker(
  BuildContext context,
  WidgetRef ref,
  DateTime selected, {
  NotifierProvider<SelectedMonthNotifier, DateTime>? provider,
}) {
  final target = provider ?? selectedMonthProvider;
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    backgroundColor: context.nc.surface,
    builder: (ctx) => _MonthPickerSheet(
      selected: selected,
      onSelected: (month) {
        ref.read(target.notifier).setMonth(month);
        Navigator.of(ctx).pop();
      },
    ),
  );
}

class _MonthPickerSheet extends StatefulWidget {
  final DateTime selected;
  final ValueChanged<DateTime> onSelected;

  const _MonthPickerSheet({required this.selected, required this.onSelected});

  @override
  State<_MonthPickerSheet> createState() => _MonthPickerSheetState();
}

class _MonthPickerSheetState extends State<_MonthPickerSheet> {
  late int _year;

  @override
  void initState() {
    super.initState();
    _year = widget.selected.year;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left_rounded),
                  color: context.nc.textPrimary,
                  onPressed: () => setState(() => _year--),
                ),
                Text(
                  '$_year',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right_rounded),
                  color: _year < now.year
                      ? context.nc.textPrimary
                      : context.nc.textMuted,
                  onPressed: _year < now.year
                      ? () => setState(() => _year++)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                childAspectRatio: 2.2,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              itemCount: 12,
              itemBuilder: (ctx, i) {
                final monthNum = i + 1;
                final date = DateTime(_year, monthNum);
                final isSelected =
                    date.year == widget.selected.year &&
                    date.month == widget.selected.month;
                final isFuture =
                    date.year > now.year ||
                    (date.year == now.year && monthNum > now.month);
                return GestureDetector(
                  onTap: isFuture ? null : () => widget.onSelected(date),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? NafiaColors.brand
                          : context.nc.scaffold,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected
                            ? NafiaColors.brand
                            : context.nc.borderLight,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      months[i],
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected
                            ? Colors.white
                            : isFuture
                            ? context.nc.textMuted
                            : context.nc.textPrimary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
