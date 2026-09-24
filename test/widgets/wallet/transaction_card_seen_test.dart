import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

class _StubCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState();
}

/// Seen/unseen on a Wallet row, and the press-and-hold that toggles it.
void main() {
  Transaction tx({bool seen = true}) => Transaction(
    id: 't-seen-1',
    accountExternalId: 'acc-1',
    title: 'Costa',
    amount: 3.2,
    date: DateTime(2026, 9, 20),
    category: 'Coffee',
    seen: seen,
  );

  final haptics = <String>[];

  setUp(() {
    haptics.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate')
            haptics.add(call.arguments as String);
          return null;
        });
  });

  Future<void> pump(
    WidgetTester tester,
    Transaction t, {
    bool showSeenState = true,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new)],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: Center(
              child: WalletTransactionCard(
                tx: t,
                showSeenState: showSeenState,
                onTap: onTap,
                onLongPress: onLongPress,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('an unseen row is marked, and says so to screen readers', (
    tester,
  ) async {
    await pump(tester, tx(seen: false));
    expect(find.bySemanticsLabel(RegExp('Not yet seen')), findsOneWidget);
  });

  testWidgets('a seen row, or any row with review off, is not marked', (
    tester,
  ) async {
    await pump(tester, tx(seen: true));
    expect(find.bySemanticsLabel(RegExp('Not yet seen')), findsNothing);

    await pump(tester, tx(seen: false), showSeenState: false);
    expect(find.bySemanticsLabel(RegExp('Not yet seen')), findsNothing);
  });

  testWidgets('an unseen row has no wash, glow, or border on the card itself', (
    tester,
  ) async {
    await pump(tester, tx(seen: false));
    final hasForegroundDecoration = tester
        .widgetList<Container>(find.byType(Container))
        .any((c) => c.foregroundDecoration != null);
    expect(
      hasForegroundDecoration,
      isFalse,
      reason: 'the only unread signal is the dot on the icon, not the card',
    );
  });

  testWidgets('a seen row has no foreground decoration at all', (tester) async {
    await pump(tester, tx(seen: true));
    final hasForegroundDecoration = tester
        .widgetList<Container>(find.byType(Container))
        .any((c) => c.foregroundDecoration != null);
    expect(hasForegroundDecoration, isFalse);
  });

  testWidgets('an unseen row shows a dot tucked into the icon corner', (
    tester,
  ) async {
    await pump(tester, tx(seen: false));
    final positioned = tester.widget<Positioned>(
      find.ancestor(
        of: find.bySemanticsLabel(RegExp('Not yet seen')),
        matching: find.byType(Positioned),
      ),
    );
    expect(positioned.top, lessThan(0));
    expect(positioned.left, lessThan(0));

    final dot =
        tester
                .widget<Container>(
                  find.descendant(
                    of: find.bySemanticsLabel(RegExp('Not yet seen')),
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;
    expect(dot.shape, BoxShape.circle);
  });

  testWidgets('a quick tap is a tap, and stays silent', (tester) async {
    var taps = 0;
    var holds = 0;
    await pump(tester, tx(), onTap: () => taps++, onLongPress: () => holds++);
    await tester.tap(find.text('Costa'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(holds, 0);
    expect(
      haptics,
      isEmpty,
      reason: 'the ramp only starts once a press is clearly a hold',
    );
  });

  testWidgets('holding builds haptics, then fires the hold and not the tap', (
    tester,
  ) async {
    var taps = 0;
    var holds = 0;
    await pump(tester, tx(), onTap: () => taps++, onLongPress: () => holds++);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Costa')),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(holds, 1);
    expect(haptics, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.lightImpact',
      'HapticFeedbackType.mediumImpact',
      'HapticFeedbackType.heavyImpact',
    ], reason: 'rising in strength, the heaviest on commit');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 0, reason: 'letting go after a hold is not also a tap');
  });

  testWidgets('a finger that moves (a scroll) cancels both', (tester) async {
    var taps = 0;
    var holds = 0;
    await pump(tester, tx(), onTap: () => taps++, onLongPress: () => holds++);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Costa')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, 40));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 0);
    expect(holds, 0);
  });
}
