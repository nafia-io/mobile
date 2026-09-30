import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';

/// The standard header for a full-screen page reached via `context.push`
/// (outside the bottom-nav shell): a left-aligned title, a back chevron, and
/// an optional set of trailing actions.
///
/// This exists because the pattern was being hand-rolled on every such screen
/// (Budgets, Rules, Categories, Tags, Subcategories, Notifications, Round Ups…)
/// and the copies had already drifted — most notably `NafiaTheme`'s
/// `appBarTheme.centerTitle` defaults to `true`, so any screen that forgot to
/// set `centerTitle: false` silently rendered a centered title unlike the rest
/// of the app. Routing every header through one widget removes that whole class
/// of drift.
///
/// The one-level-deeper editor screens (`CategoryEditorScreen`,
/// `RuleEditorScreen`) use `titleSize: 17`; everything else takes the default.
class NafiaAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;

  /// Title font size. 18 for a normal full-screen page; 17 for the deeper
  /// editor screens.
  final double titleSize;

  /// Replaces the default back chevron entirely (e.g. a close icon).
  final Widget? leading;

  /// If false, no leading widget is shown even when [leading] is null.
  final bool automaticallyImplyLeading;

  /// Runs instead of `Navigator.maybePop()` when the default back chevron is
  /// tapped. Ignored when [leading] is provided.
  final VoidCallback? onBack;

  const NafiaAppBar({
    super.key,
    required this.title,
    this.actions,
    this.titleSize = 18,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.onBack,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  /// Pops when there is something underneath; otherwise goes Home. A screen
  /// reached with `go` (a notification tap, a deep link) has no page below it,
  /// and `maybePop` would silently do nothing, leaving the user stuck.
  static void _defaultBack(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.maybePop();
    } else {
      GoRouter.of(context).go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget? leadingWidget = leading;
    if (leadingWidget == null && automaticallyImplyLeading) {
      leadingWidget = IconButton(
        icon: Icon(
          Icons.arrow_back_ios_new_rounded,
          size: 18,
          color: context.nc.textPrimary,
        ),
        onPressed: onBack ?? () => _defaultBack(context),
      );
    }

    return AppBar(
      backgroundColor: context.nc.scaffold,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: automaticallyImplyLeading,
      leading: leadingWidget,
      centerTitle: false,
      title: Text(
        title,
        style: TextStyle(
          fontSize: titleSize,
          fontWeight: FontWeight.w800,
          color: context.nc.textPrimary,
          letterSpacing: -0.5,
        ),
      ),
      actions: actions,
    );
  }
}
