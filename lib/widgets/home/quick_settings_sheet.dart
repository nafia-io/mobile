import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../providers/home_display_prefs_provider.dart';
import '../../providers/theme_provider.dart';
import '../switch_row.dart';

/// Opens the Home header's quick-settings sheet — appearance, which optional
/// Home-hero stat chips are shown, and a pointer to the Overview
/// drag-to-reorder gesture. Reached from the `tune_rounded` icon in
/// `HomeCollapsingHeader`. Always the root navigator: Home sits inside
/// `ScaffoldWithNavBar`, and without it the sheet would render under the
/// shell's floating nav bar.
///
/// The modal's `backgroundColor`/`shape` are deliberately left at their
/// transparent/null defaults here — `showModalBottomSheet` captures that
/// color once, at open time, so a `context.nc.surface` passed to the call
/// itself would freeze at whichever theme was active when the sheet opened.
/// Since this is the one sheet in the app whose own content can flip the
/// theme while it's still open, the rounded surface is drawn *inside* the
/// builder instead, where it re-evaluates on every rebuild the theme change
/// triggers.
Future<void> showQuickSettingsSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _QuickSettingsSheet(),
  );
}

class _QuickSettingsSheet extends ConsumerWidget {
  const _QuickSettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    final display = ref.watch(homeDisplayPrefsProvider);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      // Short content sizes to itself; on a short device or with large system
      // text it caps and scrolls instead of overflowing — same shape as the
      // tag picker sheet (see mobile/CLAUDE.md's "Height is a cap, not a
      // fixed size").
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: 0.8 * MediaQuery.sizeOf(context).height,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                const SizedBox(height: 20),
                Text(
                  'Quick Settings',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 20),
                _SectionLabel('APPEARANCE'),
                const SizedBox(height: 10),
                _AppearanceRow(currentMode: themeMode),
                const SizedBox(height: 20),
                _SectionLabel('HOME NUMBERS'),
                const SizedBox(height: 10),
                SwitchRow(
                  title: 'Show Sadaqah',
                  subtitle: 'Sadaqah chip on the Home totals',
                  value: display.showSadaqah,
                  onChanged: (value) => ref
                      .read(homeDisplayPrefsProvider.notifier)
                      .setShowSadaqah(value),
                ),
                const SizedBox(height: 10),
                SwitchRow(
                  title: 'Show Debt',
                  subtitle: 'Debt chip on the Home totals',
                  value: display.showDebt,
                  onChanged: (value) => ref
                      .read(homeDisplayPrefsProvider.notifier)
                      .setShowDebt(value),
                ),
                const SizedBox(height: 16),
                const _ReorderHint(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: context.nc.textMuted,
      ),
    );
  }
}

/// Same shape as Settings' former Appearance card — kept as its own row
/// rather than a `SwitchRow` because it needs a custom trailing control
/// (theme chips) instead of a switch.
class _AppearanceRow extends ConsumerWidget {
  const _AppearanceRow({required this.currentMode});

  final ThemeMode currentMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.nc.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.brightness_6_outlined,
              size: 16,
              color: NafiaColors.brand,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Theme',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: context.nc.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Light, dark, or match your device',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.nc.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: ThemeMode.values.map((mode) {
              final isSelected = currentMode == mode;
              final label = switch (mode) {
                ThemeMode.system => 'Auto',
                ThemeMode.light => 'Light',
                ThemeMode.dark => 'Dark',
              };
              return Padding(
                padding: const EdgeInsets.only(left: 6),
                child: GestureDetector(
                  onTap: () => ref.read(themeProvider.notifier).setTheme(mode),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? NafiaColors.brand
                          : context.nc.surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? Colors.white
                            : context.nc.textSecondary,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

/// A quiet, non-dismissible pointer to the Overview drag-to-reorder gesture
/// — that reorder has no visible handle at all (see `HomeOverviewBento`), so
/// this sheet is the one place the app tells the user it exists. Not a
/// `DismissibleInfoBanner`: this sheet is already opened deliberately, not
/// something sitting on the Home screen competing for attention, so there's
/// nothing to dismiss-forever.
class _ReorderHint extends StatelessWidget {
  const _ReorderHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.drag_indicator_rounded,
            size: 18,
            color: context.nc.textMuted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Tip: long-press a card under Overview to drag and reorder it.',
              style: TextStyle(
                fontSize: 12,
                color: context.nc.textSecondary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
