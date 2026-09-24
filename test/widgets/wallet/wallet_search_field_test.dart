import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/wallet/wallet_search_field.dart';

/// The Wallet search box — always a real text field, never collapsed behind
/// an icon button.
void main() {
  Future<void> pump(
    WidgetTester tester,
    TextEditingController controller, {
    ValueChanged<String>? onChanged,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: WalletSearchField(
              controller: controller,
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('always shows a text field, no collapsed button', (tester) async {
    final controller = TextEditingController();
    await pump(tester, controller);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.bySemanticsLabel('Search'), findsOneWidget);
  });

  testWidgets('typing calls onChanged with the typed text', (tester) async {
    final controller = TextEditingController();
    final changes = <String>[];
    await pump(tester, controller, onChanged: changes.add);
    await tester.enterText(find.byType(TextField), 'costa');
    expect(changes, ['costa']);
  });

  testWidgets('no clear button until there is text', (tester) async {
    final controller = TextEditingController();
    await pump(tester, controller);
    expect(find.bySemanticsLabel('Clear search'), findsNothing);
  });

  testWidgets('the clear button clears the text but keeps the field open', (
    tester,
  ) async {
    final controller = TextEditingController();
    final changes = <String>[];
    await pump(tester, controller, onChanged: changes.add);
    await tester.enterText(find.byType(TextField), 'costa');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Clear search'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Clear search'));
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
    expect(changes.last, isEmpty);
    expect(
      find.byType(TextField),
      findsOneWidget,
      reason: 'clearing never collapses the field',
    );
  });
}
