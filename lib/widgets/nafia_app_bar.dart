import 'package:flutter/material.dart';
import 'navigation/back_title_header.dart';
import 'navigation/header_back_button.dart';

/// The standard header for a full-screen page reached via `context.push`
/// (outside the bottom-nav shell): the brand banner with a back button, a
/// Fraunces title and optional trailing [HeaderActionButton]s — the same banner
/// Wallet / Insights / Deen open with, so every page in the app reads as one
/// family. It is [BackTitleHeader], wrapped to sit in a `Scaffold.appBar` slot.
///
/// This exists because the header was being hand-rolled on every such screen
/// (Budgets, Rules, Categories, Tags, Subcategories, Notifications, Round Ups…)
/// and the copies had already drifted. Routing every header through one widget
/// removes that whole class of drift. A screen that needs its own collapsing
/// header (Profile, Category detail) is the exception, not the pattern.
class NafiaAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;

  /// Trailing [HeaderActionButton]s.
  final List<Widget> actions;

  /// Runs instead of the default back (pop, else Home) — e.g. a wizard that
  /// steps back a phase before it leaves.
  final VoidCallback? onBack;

  const NafiaAppBar({
    super.key,
    required this.title,
    this.actions = const [],
    this.onBack,
  });

  /// The banner's content height. `Scaffold` adds the status-bar inset on top
  /// of this, which [BackTitleHeader]'s own `SafeArea` then fills.
  @override
  Size get preferredSize =>
      const Size.fromHeight(BackTitleHeader.contentHeight);

  /// See [BackTitleHeader.bodyGap].
  static const double bodyGap = BackTitleHeader.bodyGap;

  /// Pops when there is something underneath; otherwise goes Home.
  static void defaultBack(BuildContext context) => popOrGoHome(context);

  @override
  Widget build(BuildContext context) =>
      BackTitleHeader(title: title, onBack: onBack, actions: actions);
}
