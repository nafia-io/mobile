import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../utils/currencies.dart';

/// Bottom sheet for choosing a reporting currency. Returns the picked ISO code,
/// or null if dismissed.
///
/// [supported] is the set of codes the backend can convert into (from /auth/me).
/// When non-empty the list is filtered to it, so a user can't pick a currency
/// that would leave every figure unconverted. Empty ⇒ no filtering (older
/// server, or session not yet resolved).
Future<String?> showCurrencyPickerSheet(
  BuildContext context, {
  required String selected,
  List<String> supported = const [],
  String title = 'Reporting currency',
  String subtitle =
      'Balances and insights are converted into this currency at '
      'ECB reference rates.',
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _CurrencyPickerSheet(
      selected: selected.toUpperCase(),
      supported: supported.map((e) => e.toUpperCase()).toSet(),
      title: title,
      subtitle: subtitle,
    ),
  );
}

class _CurrencyPickerSheet extends StatelessWidget {
  final String selected;
  final Set<String> supported;
  final String title;
  final String subtitle;
  const _CurrencyPickerSheet({
    required this.selected,
    required this.supported,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final base = supported.isEmpty
        ? kCommonCurrencies
        : kCommonCurrencies.where((c) => supported.contains(c.$1)).toList();
    // A currently-selected code that isn't in the (filtered) list still shows,
    // pinned to the top, so the picker always reflects the real current value —
    // even when it's one we can no longer convert.
    final entries = <(String, String)>[
      if (base.every((c) => c.$1 != selected)) (selected, selected),
      ...base,
    ];

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: context.nc.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: context.nc.textSecondary,
                ),
              ),
            ),
          ),
          Divider(height: 1, color: context.nc.border.withValues(alpha: 0.6)),
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              padding: EdgeInsets.only(
                top: 4,
                bottom: 12 + MediaQuery.paddingOf(context).bottom,
              ),
              itemCount: entries.length,
              itemBuilder: (context, i) {
                final (code, name) = entries[i];
                final isSelected = code == selected;
                return _CurrencyRow(
                  code: code,
                  name: name,
                  selected: isSelected,
                  onTap: () => Navigator.of(context).pop(code),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CurrencyRow extends StatelessWidget {
  final String code;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  const _CurrencyRow({
    required this.code,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = NafiaColors.brand;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Row(
          children: [
            // Fixed-size ISO-code badge — uniform width for every currency, unlike
            // the locale-formatted symbol which varies from "$" to "Rs" to a word.
            Container(
              width: 46,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? accent.withValues(alpha: 0.12)
                    : context.nc.muted,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                code,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: selected ? accent : context.nc.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? accent : context.nc.textPrimary,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 20, color: accent),
          ],
        ),
      ),
    );
  }
}
