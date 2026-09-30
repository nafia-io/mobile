import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/nafia_switch.dart';

Widget _wrap(
  Widget child, {
  required ThemeData theme,
  required Color background,
}) => MaterialApp(
  theme: theme,
  home: Scaffold(
    body: Container(
      color: background,
      child: Center(child: child),
    ),
  ),
);

Color _trackColor(WidgetTester tester) {
  final container = tester.widget<AnimatedContainer>(
    find.byType(AnimatedContainer),
  );
  return (container.decoration as BoxDecoration).color!;
}

void main() {
  for (final entry in {
    'light': () => NafiaTheme.light,
    'dark': () => NafiaTheme.dark,
  }.entries) {
    testWidgets(
      '${entry.key}: ON track never matches the muted background it sits on',
      (tester) async {
        final theme = entry.value();
        final muted = theme.extension<NafiaThemeExt>()!.muted;
        await tester.pumpWidget(
          _wrap(
            NafiaSwitch(value: true, onChanged: (_) {}),
            theme: theme,
            background: muted,
          ),
        );

        final onTrack = _trackColor(tester);
        expect(onTrack, isNot(equals(muted)));
        expect(onTrack, NafiaColors.brand);
      },
    );

    testWidgets(
      '${entry.key}: OFF track never matches the muted background it sits on',
      (tester) async {
        final theme = entry.value();
        final muted = theme.extension<NafiaThemeExt>()!.muted;
        await tester.pumpWidget(
          _wrap(
            NafiaSwitch(value: false, onChanged: (_) {}),
            theme: theme,
            background: muted,
          ),
        );

        final offTrack = _trackColor(tester);
        expect(offTrack, isNot(equals(muted)));
      },
    );

    testWidgets(
      '${entry.key}: ON and OFF track colors are distinguishable from each other',
      (tester) async {
        final theme = entry.value();
        final background = theme.extension<NafiaThemeExt>()!.muted;

        await tester.pumpWidget(
          _wrap(
            NafiaSwitch(value: true, onChanged: (_) {}),
            theme: theme,
            background: background,
          ),
        );
        final onTrack = _trackColor(tester);

        await tester.pumpWidget(
          _wrap(
            NafiaSwitch(value: false, onChanged: (_) {}),
            theme: theme,
            background: background,
          ),
        );
        final offTrack = _trackColor(tester);

        expect(onTrack, isNot(equals(offTrack)));
      },
    );

    testWidgets(
      '${entry.key}: disabled state dims without changing which color underlies it',
      (tester) async {
        final theme = entry.value();
        final background = theme.extension<NafiaThemeExt>()!.muted;

        await tester.pumpWidget(
          _wrap(
            const NafiaSwitch(value: false, onChanged: null),
            theme: theme,
            background: background,
          ),
        );
        final disabledOpacity = tester
            .widget<Opacity>(find.byType(Opacity))
            .opacity;
        final disabledTrack = _trackColor(tester);

        await tester.pumpWidget(
          _wrap(
            NafiaSwitch(value: false, onChanged: (_) {}),
            theme: theme,
            background: background,
          ),
        );
        final enabledOpacity = tester
            .widget<Opacity>(find.byType(Opacity))
            .opacity;
        final enabledTrack = _trackColor(tester);

        expect(disabledOpacity, lessThan(enabledOpacity));
        expect(disabledTrack, enabledTrack);
      },
    );

    testWidgets(
      '${entry.key}: invokes onChanged with the flipped value when tapped',
      (tester) async {
        bool? toggled;
        final theme = entry.value();
        await tester.pumpWidget(
          _wrap(
            NafiaSwitch(value: false, onChanged: (v) => toggled = v),
            theme: theme,
            background: theme.extension<NafiaThemeExt>()!.muted,
          ),
        );

        await tester.tap(find.byType(NafiaSwitch));
        expect(toggled, isTrue);
      },
    );

    testWidgets('${entry.key}: disabled switch does not respond to taps', (
      tester,
    ) async {
      final theme = entry.value();
      await tester.pumpWidget(
        _wrap(
          const NafiaSwitch(value: false, onChanged: null),
          theme: theme,
          background: theme.extension<NafiaThemeExt>()!.muted,
        ),
      );

      await tester.tap(find.byType(NafiaSwitch));
      expect(tester.takeException(), isNull);
    });
  }
}
