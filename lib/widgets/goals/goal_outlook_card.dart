import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/goal.dart';
import '../../models/goal_outlook.dart';
import '../../providers/goal_history_provider.dart';
import '../../providers/goal_plan_provider.dart';
import '../../providers/goals_provider.dart';
import '../../utils/currency_format.dart';
import '../confirmation_sheet.dart';
import '../glass_card.dart';
import '../motion.dart';
import '../skeleton_text.dart';
import '../tap_scale_button.dart';
import '../top_toast.dart';
import 'create/projection_chart.dart';

part 'goal_outlook_card/this_month.dart';
part 'goal_outlook_card/coming_up.dart';
part 'goal_outlook_card/where_it_lands.dart';
part 'goal_outlook_card/chart_details.dart';

/// A goal's outlook on its screen: this month first (what is left of the portion, whether the
/// month is on pace for it at the usual spending, and what to do about it), then the months coming
/// up, then where the goal lands and — when that is after its date — the one-tap fixes. The chart
/// and the figures behind it fold away under "Chart & details".
///
/// Everything comes from `GET /goals/{id}/outlook`, which reads the same walk and forecast as the
/// goals list and the Insights set-aside card: the screens cannot disagree.
class GoalOutlookCard extends ConsumerWidget {
  final Goal goal;

  /// Opens the goal's edit sheet (for "Add a date").
  final VoidCallback? onEdit;
  const GoalOutlookCard({super.key, required this.goal, this.onEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(goalOutlookProvider(goal.id));
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      // The skeleton gives way to the card (and the card to a fresh one) with a fade, not a swap.
      child: AnimatedSwitcher(
        duration: motionFor(context, const Duration(milliseconds: 260)),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        child: async.when(
          loading: () => const _OutlookSkeleton(key: ValueKey('loading')),
          error: (_, _) => _OutlookError(
            key: const ValueKey('error'),
            onRetry: () => ref.invalidate(goalOutlookProvider(goal.id)),
          ),
          data: (o) => o.verdict == GoalOutlookVerdict.done
              ? const SizedBox(key: ValueKey('done'), width: double.infinity)
              : KeyedSubtree(
                  key: const ValueKey('outlook'),
                  child: _Outlook(goal: goal, o: o, onEdit: onEdit),
                ),
        ),
      ),
    );
  }
}

class _Outlook extends StatelessWidget {
  final Goal goal;
  final GoalOutlook o;
  final VoidCallback? onEdit;
  const _Outlook({required this.goal, required this.o, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final m = o.thisMonth;
    return Container(
      key: const Key('goal-outlook-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ThisMonth(o: o),
          if (o.upcoming.isNotEmpty) ...[
            const SizedBox(height: 18),
            _ComingUp(o: o),
          ],
          const SizedBox(height: 18),
          _Landing(goal: goal, o: o, onEdit: onEdit),
          if (o.series.length >= 2 || o.typicalSurplus != null) ...[
            const SizedBox(height: 6),
            _Details(o: o, m: m),
          ],
        ],
      ),
    );
  }
}

String _money(double v, String currency) =>
    formatAmount(v, currency, decimalDigits: 0);
