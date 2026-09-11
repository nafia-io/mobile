import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether `SwipeableBranchContainer` is currently mid-slide between two
/// bottom-nav branches (Home/Wallet/Insights/Deen).
///
/// `ScaffoldWithNavBar`'s nav bar watches this to ignore a tap that lands
/// before the current transition finishes. Without it, a fast second tap
/// mid-slide would retarget the in-flight animation toward a third tab —
/// technically handled cleanly (see `SwipeableBranchContainer`'s own
/// interrupted-transition guard), but felt like the bar hadn't registered
/// the first tap and then overshot past the intended destination.
class BranchTransitionNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) {
    if (state != value) state = value;
  }
}

final branchTransitionInProgressProvider =
    NotifierProvider<BranchTransitionNotifier, bool>(
      BranchTransitionNotifier.new,
    );
