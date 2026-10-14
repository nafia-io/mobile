import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/accounts/add_to_wallet_sheet.dart';

void main() {
  testWidgets('offers a bank, an asset, and a debt or loan (managed in Deen)', (
    tester,
  ) async {
    AddToWalletChoice? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async =>
                    picked = await showAddToWalletSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Add to Nafia'), findsOneWidget);
    expect(find.text('Connect a bank'), findsOneWidget);
    expect(find.text('Add an asset'), findsOneWidget);
    expect(find.text('Record a debt or loan'), findsOneWidget);
    expect(find.textContaining('Managed in Deen'), findsOneWidget);

    await tester.tap(find.text('Record a debt or loan'));
    await tester.pumpAndSettle();
    expect(picked, AddToWalletChoice.recordAmanah);
  });
}
