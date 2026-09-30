import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/clock_provider.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';

/// A clock we can push forward by hand, standing in for the real midnight timer
/// (no `WidgetsBinding` observer, no `Timer`).
class _TestClock extends ClockDayNotifier {
  DateTime _value = DateTime(2026, 8, 31);
  @override
  DateTime build() => _value;
  void set(DateTime d) {
    _value = d;
    state = d;
  }
}

void main() {
  ProviderContainer makeContainer(_TestClock clock) => ProviderContainer(
    overrides: [clockDayProvider.overrideWith(() => clock)],
  );

  test(
    'advances into the new month when it was sitting on the current one',
    () {
      final clock = _TestClock();
      final c = makeContainer(clock);
      addTearDown(c.dispose);

      // Force the notifier to build against the fake clock's initial value.
      c.read(selectedMonthProvider.notifier).state = DateTime(2026, 8, 1);
      expect(c.read(selectedMonthProvider), DateTime(2026, 8, 1));

      clock.set(DateTime(2026, 9, 1)); // midnight on the 1st

      expect(c.read(selectedMonthProvider), DateTime(2026, 9, 1));
    },
  );

  test('leaves a manually-picked past month alone across a rollover', () {
    final clock = _TestClock();
    final c = makeContainer(clock);
    addTearDown(c.dispose);

    c
        .read(selectedMonthProvider.notifier)
        .setMonth(DateTime(2026, 5, 1)); // user navigated back
    expect(c.read(selectedMonthProvider), DateTime(2026, 5, 1));

    clock.set(DateTime(2026, 9, 1));

    expect(c.read(selectedMonthProvider), DateTime(2026, 5, 1));
  });

  test('a same-month day rollover does nothing', () {
    final clock = _TestClock();
    final c = makeContainer(clock);
    addTearDown(c.dispose);

    c.read(selectedMonthProvider.notifier).state = DateTime(2026, 8, 1);
    clock.set(DateTime(2026, 8, 20)); // still August

    expect(c.read(selectedMonthProvider), DateTime(2026, 8, 1));
  });
}
