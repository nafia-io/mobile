import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';

/// Regression guard for a real, silent bug: Material 3's default OFF-state
/// switch track resolves to colorScheme.surfaceContainerHighest, which both
/// themes deliberately alias to their own `muted` color — so a Switch sitting
/// on a context.nc.muted container (every _SwitchRow-style toggle in this
/// app) rendered its OFF track the same color as its own background and
/// visually disappeared. NafiaTheme now overrides switchTheme explicitly.
void main() {
  for (final entry in {
    'light': () => NafiaTheme.light,
    'dark': () => NafiaTheme.dark,
  }.entries) {
    testWidgets(
      '${entry.key}: OFF-state switch track differs from the muted background color',
      (tester) async {
        final theme = entry.value();
        final switchTheme = theme.switchTheme;
        final muted = theme.extension<NafiaThemeExt>()!.muted;
        final offTrack = switchTheme.trackColor?.resolve({});
        expect(offTrack, isNotNull);
        expect(offTrack, isNot(equals(muted)));
      },
    );

    testWidgets('${entry.key}: ON-state switch track is the brand color', (
      tester,
    ) async {
      final switchTheme = entry.value().switchTheme;
      final onTrack = switchTheme.trackColor?.resolve({WidgetState.selected});
      expect(onTrack, NafiaColors.brand);
    });

    testWidgets(
      '${entry.key}: OFF and ON thumb colors are distinguishable from each other',
      (tester) async {
        final switchTheme = entry.value().switchTheme;
        final offThumb = switchTheme.thumbColor?.resolve({});
        final onThumb = switchTheme.thumbColor?.resolve({WidgetState.selected});
        expect(offThumb, isNotNull);
        expect(onThumb, isNotNull);
        expect(offThumb, isNot(equals(onThumb)));
      },
    );
  }
}
