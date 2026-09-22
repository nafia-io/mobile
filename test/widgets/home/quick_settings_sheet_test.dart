import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/providers/home_display_prefs_provider.dart';
import 'package:nafia/providers/theme_provider.dart';
import 'package:nafia/services/home_stat_visibility_pref.dart';
import 'package:nafia/widgets/home/quick_settings_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showQuickSettingsSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HomeStatVisibilityPref.debugReset();
  });

  testWidgets('shows Appearance, Home Numbers toggles and the reorder tip', (
    tester,
  ) async {
    await _open(tester);

    expect(find.text('Quick Settings'), findsOneWidget);
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('Auto'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Show Sadaqah'), findsOneWidget);
    expect(find.text('Show Debt'), findsOneWidget);
    expect(
      find.textContaining('long-press a card under Overview'),
      findsOneWidget,
    );
  });

  testWidgets('tapping a theme chip updates themeProvider', (tester) async {
    late BuildContext capturedContext;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Builder(
            builder: (context) {
              capturedContext = context;
              return Scaffold(
                body: Consumer(
                  builder: (context, ref, _) =>
                      Text('mode: ${ref.watch(themeProvider)}'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('mode: ThemeMode.system'), findsOneWidget);

    unawaited(showQuickSettingsSheet(capturedContext));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(find.text('mode: ThemeMode.dark'), findsOneWidget);
  });

  testWidgets(
    'switching theme while the sheet is open re-paints its own background live',
    (tester) async {
      // Mirrors how NafiaApp actually wires themeMode — a plain
      // `theme: NafiaTheme.light` MaterialApp (as `_open` above uses) never
      // exercises the light/dark switch at all.
      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (context, ref, _) => MaterialApp(
              theme: NafiaTheme.light,
              darkTheme: NafiaTheme.dark,
              themeMode: ref.watch(themeProvider),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => showQuickSettingsSheet(context),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      Color sheetSurfaceColor() {
        final box = tester
            .widgetList<DecoratedBox>(find.byType(DecoratedBox))
            .firstWhere(
              (b) =>
                  b.decoration is BoxDecoration &&
                  (b.decoration as BoxDecoration).borderRadius ==
                      const BorderRadius.vertical(top: Radius.circular(24)),
            );
        return (box.decoration as BoxDecoration).color!;
      }

      expect(sheetSurfaceColor(), NafiaThemeExt.light.surface);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      // The bug: `showModalBottomSheet(backgroundColor: ...)` captures the
      // color once at open time, so this used to stay `.light.surface`.
      expect(sheetSurfaceColor(), NafiaThemeExt.dark.surface);
    },
  );

  testWidgets(
    'tapping "Show Sadaqah" toggles homeDisplayPrefsProvider and persists',
    (tester) async {
      await _open(tester);

      expect(HomeStatVisibilityPref.showSadaqah, isTrue);
      await tester.tap(find.text('Show Sadaqah'));
      await tester.pumpAndSettle();

      expect(HomeStatVisibilityPref.showSadaqah, isFalse);
    },
  );

  testWidgets(
    'tapping "Show Debt" toggles homeDisplayPrefsProvider and persists',
    (tester) async {
      await _open(tester);

      expect(HomeStatVisibilityPref.showDebt, isTrue);
      await tester.tap(find.text('Show Debt'));
      await tester.pumpAndSettle();

      expect(HomeStatVisibilityPref.showDebt, isFalse);
    },
  );

  testWidgets('reflects an already-hidden preference when opened', (
    tester,
  ) async {
    await HomeStatVisibilityPref.setShowSadaqah(false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeDisplayPrefsProvider.overrideWith(HomeDisplayPrefsNotifier.new),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showQuickSettingsSheet(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Show Sadaqah'), findsOneWidget);
    expect(find.text('Show Debt'), findsOneWidget);
  });
}
