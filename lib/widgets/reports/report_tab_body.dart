import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import 'report_control_row.dart';

/// The frame all three Reports tabs share: pull-to-refresh, the nav-bar-aware
/// scroll padding, the [ReportControlRow] pinned to the top of the list, and
/// the gap beneath it. A tab supplies only what is actually its own —
/// [children] (its cards/charts) and what a refresh should re-fetch.
///
/// Income and Spending are literally the same tab (`BreakdownTab`) over a
/// different flow; Cash Flow differs only in its content.
///
/// A tab with nothing to show passes [emptyState] instead: it replaces [children] and is
/// centred in the space left below the control row and above the nav bar (the visible
/// area — see [NavAwareEmptyState]), rather than left stranded at the top of a tall, empty
/// list. The control row stays, since changing the month or the filter is how the user gets
/// out of the empty state; and the page still pulls to refresh.
class ReportTabBody extends StatelessWidget {
  const ReportTabBody({
    super.key,
    required this.onRefresh,
    this.children = const [],
    this.emptyState,
  });

  final Future<void> Function() onRefresh;
  final List<Widget> children;

  /// Shown, centred, in place of [children].
  final Widget? emptyState;

  @override
  Widget build(BuildContext context) {
    final empty = emptyState;
    return RefreshIndicator(
      color: NafiaColors.brand,
      onRefresh: onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 16),
              child: ReportControlRow(),
            ),
          ),
          if (empty != null)
            NavAwareEmptyState(child: empty)
          else
            SliverPadding(
              padding: EdgeInsets.only(bottom: context.navBarClearance + 8),
              sliver: SliverList(delegate: SliverChildListDelegate(children)),
            ),
        ],
      ),
    );
  }
}
