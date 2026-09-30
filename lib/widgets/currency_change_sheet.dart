import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/currency_change_preview.dart';
import '../utils/currency_format.dart';

/// Asks what should happen to the user's typed goal targets and budget limits when
/// their reporting currency changes.
///
/// Returns `true` to convert them at today's rate, `false` to keep the digits and
/// simply re-label them, and `null` if the sheet was dismissed — which abandons the
/// currency change entirely rather than picking a default on the user's behalf.
///
/// Not a [showConfirmationSheet]: that takes a plain `body` string and can't render
/// a before/after list, and neither choice here is destructive. Built in its image
/// otherwise, so it reads as the same surface.
Future<bool?> showCurrencyChangeSheet(
  BuildContext context, {
  required CurrencyChangePreview preview,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _CurrencyChangeSheet(preview: preview),
  );
}

class _CurrencyChangeSheet extends StatelessWidget {
  const _CurrencyChangeSheet({required this.preview});

  final CurrencyChangePreview preview;

  @override
  Widget build(BuildContext context) {
    final canConvert = preview.canConvert;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        // A user with a dozen goals and a dozen budgets overflows the default
        // 9/16 cap, so the list scrolls internally rather than the sheet clipping.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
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
              child: _Header(preview: preview),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                children: [
                  if (preview.goals.isNotEmpty)
                    _Section(
                      title: 'GOALS',
                      items: preview.goals,
                      from: preview.from,
                      to: preview.to,
                    ),
                  if (preview.budgets.isNotEmpty) ...[
                    if (preview.goals.isNotEmpty) const SizedBox(height: 20),
                    _Section(
                      title: 'BUDGETS',
                      items: preview.budgets,
                      from: preview.from,
                      to: preview.to,
                      // The rewrite covers every effective-dated row, not just the
                      // one shown — say so rather than letting it look partial.
                      footnote: 'Past months’ limits move too.',
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (canConvert) ...[
                    // Pinned above the buttons rather than at the end of the scroll
                    // area: rounding isn't reversible, so this caveat must not be
                    // something the user can scroll straight past.
                    Text(
                      'Rounded to whole amounts. Switching back later won’t '
                      'restore the exact figures.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: context.nc.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: NafiaColors.brand,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Convert my amounts',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: TextButton.styleFrom(
                      backgroundColor: context.nc.muted,
                      foregroundColor: context.nc.textSecondary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      canConvert ? 'Keep the numbers' : 'Switch anyway',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.preview});

  final CurrencyChangePreview preview;

  @override
  Widget build(BuildContext context) {
    final rate = preview.rate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Switch to ${preview.to}?',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          rate == null
              // No rate means converting isn't on offer at all — say why, rather
              // than showing a disabled button with no explanation.
              ? 'We can’t get today’s ${preview.to} rate, so your targets and '
                    'budgets will keep their current numbers.'
              : 'Your goal targets and budget limits are in ${preview.from}. '
                    'Convert them at today’s rate, or keep the numbers as they are.',
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: context.nc.textSecondary,
          ),
        ),
        if (rate != null) ...[
          const SizedBox(height: 12),
          Text(
            '1 ${preview.from} = ${formatAmount(rate, preview.to, decimalDigits: 4)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.items,
    required this.from,
    required this.to,
    this.footnote,
  });

  final String title;
  final List<CurrencyChangeItem> items;
  final String from;
  final String to;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: context.nc.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        ...items.map((item) => _Row(item: item, from: from, to: to)),
        if (footnote != null) ...[
          const SizedBox(height: 8),
          Text(
            footnote!,
            style: TextStyle(fontSize: 12, color: context.nc.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.from, required this.to});

  final CurrencyChangeItem item;
  final String from;
  final String to;

  @override
  Widget build(BuildContext context) {
    final toAmount = item.toAmount;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            formatAmount(item.fromAmount, from),
            style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
          ),
          if (toAmount != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Icon(
                Icons.arrow_forward_rounded,
                size: 14,
                color: context.nc.textSecondary,
              ),
            ),
            Text(
              formatAmount(toAmount, to),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: context.nc.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
