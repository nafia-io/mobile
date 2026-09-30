import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The current local calendar date (at midnight), updated when the wall clock
/// crosses into a new day — including while the app sits open across midnight.
///
/// One shared source so every screen that shows "this month" data rolls over
/// together. Previously only the Home screen had a midnight `Timer`; the Insights
/// and Budget month pickers, and the day-relative labels elsewhere, were left
/// pointing at yesterday until the user navigated.
///
/// Watch it (e.g. from `NafiaApp`) to keep the timer armed. It also re-checks on
/// app resume via its own lifecycle observer, since a backgrounded timer can fire
/// late or not at all.
class ClockDayNotifier extends Notifier<DateTime> with WidgetsBindingObserver {
  Timer? _timer;

  @override
  DateTime build() {
    WidgetsBinding.instance.addObserver(this);
    _armTimer();
    ref.onDispose(() {
      _timer?.cancel();
      WidgetsBinding.instance.removeObserver(this);
    });
    return _today();
  }

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void _armTimer() {
    _timer?.cancel();
    final now = DateTime.now();
    // First of *next* day; the constructor normalises `day + 1` across month ends.
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _timer = Timer(
      nextMidnight.difference(now) + const Duration(seconds: 1),
      () {
        _tick();
        _armTimer();
      },
    );
  }

  void _tick() {
    final today = _today();
    if (today != state) state = today;
  }

  /// Poke after a resume or a timezone change — the timer may have drifted.
  void refresh() {
    _tick();
    _armTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed) refresh();
  }
}

final clockDayProvider = NotifierProvider<ClockDayNotifier, DateTime>(
  ClockDayNotifier.new,
);
