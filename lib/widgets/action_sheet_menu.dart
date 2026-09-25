import 'package:flutter/material.dart';
import '../config/theme.dart';

/// The drag handle + title (+ optional one-line subtitle, + optional leading
/// avatar) shared by every "..."/"+" bottom-sheet menu in the app — Add to
/// Wallet, Sadaqah, Round Ups, Goal/Budget/Amanah options. Public so a sheet
/// with custom per-row logic (e.g. the Amanah actions sheet, which reads a
/// Riverpod notifier per row instead of just popping a value) can still use
/// the same chrome without going through [showActionSheetMenu].
class ActionSheetMenuHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;

  const ActionSheetMenuHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final titleColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
          ),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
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
        leading == null
            ? titleColumn
            : Row(
                children: [
                  leading!,
                  const SizedBox(width: 12),
                  Expanded(child: titleColumn),
                ],
              ),
      ],
    );
  }
}

/// One row in a [showActionSheetMenu] sheet, or in a custom-built one that
/// wants matching chrome — an icon plate, a title, and a one-line subtitle.
class ActionSheetMenuRow extends StatelessWidget {
  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const ActionSheetMenuRow({
    super.key,
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One selectable option in a [showActionSheetMenu] sheet — an
/// [ActionSheetMenuRow]'s content plus the value popped when it's tapped.
class ActionSheetMenuItem<T> {
  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final String title;
  final String subtitle;
  final T value;

  const ActionSheetMenuItem({
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.value,
  });
}

/// Shows the app's standard "..."/"+" bottom-sheet menu: a drag handle, a
/// title (with an optional subtitle or leading avatar), and a list of
/// icon-plate rows separated by dividers, each popping its own value when
/// tapped. This is the shared shape behind `showAddToWalletSheet`,
/// `showSadaqahMenuSheet`, `showRoundUpsOptionsSheet`, `showGoalOptionsSheet`
/// and `showBudgetOptionsSheet` — root navigator, `nc.surface`, 24pt top
/// radius, same as `showConfirmationSheet`/`showTagEditorSheet`.
///
/// Reach for [ActionSheetMenuHeader]/[ActionSheetMenuRow] directly instead
/// when a menu needs custom per-row logic rather than a single popped value
/// (see the Amanah record's actions sheet in `deen_widgets.dart`).
Future<T?> showActionSheetMenu<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  Widget? headerLeading,
  required List<ActionSheetMenuItem<T>> items,
  bool isScrollControlled = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: isScrollControlled,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      final bottom = MediaQuery.paddingOf(sheetCtx).bottom;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ActionSheetMenuHeader(
              title: title,
              subtitle: subtitle,
              leading: headerLeading,
            ),
            const SizedBox(height: 20),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, color: sheetCtx.nc.borderLight),
              ActionSheetMenuRow(
                icon: items[i].icon,
                iconBackground: items[i].iconBackground,
                iconColor: items[i].iconColor,
                title: items[i].title,
                subtitle: items[i].subtitle,
                onTap: () => Navigator.of(sheetCtx).pop(items[i].value),
              ),
            ],
          ],
        ),
      );
    },
  );
}
