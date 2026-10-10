import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/top_toast.dart';
import 'package:nafia/widgets/profile/name_sheet.dart';

/// Opens the sheet over a bare page and exposes what it resolved to.
class _Harness {
  _Harness(this.tester);
  final WidgetTester tester;
  String? result;
  bool resolved = false;

  Future<void> open({
    required Future<String> Function(String) onSave,
    String? initialName,
    bool playful = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await showNameSheet(
                    context,
                    onSave: onSave,
                    initialName: initialName,
                    playful: playful,
                  );
                  resolved = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }
}

Finder get _field => find.byType(TextField);
Finder _button(String label) =>
    find.widgetWithText(ElevatedButton, label, skipOffstage: false);

void main() {
  testWidgets(
    'the first ask speaks in the playful voice, with a joke for an exit',
    (tester) async {
      await _Harness(tester).open(onSave: (n) async => n, playful: true);

      expect(find.text('Salaam… and you are?'), findsOneWidget);
      expect(find.text('ما اسمك؟'), findsOneWidget);
      expect(find.textContaining('habibi'), findsOneWidget);
      expect(find.text('Save my name'), findsOneWidget);
      expect(find.text('Maybe later, inshaAllah'), findsOneWidget);
    },
  );

  testWidgets('editing an existing name opens the plain voice, prefilled', (
    tester,
  ) async {
    await _Harness(
      tester,
    ).open(onSave: (n) async => n, initialName: 'Omar Farouk');

    expect(find.text('Your name'), findsOneWidget);
    expect(find.textContaining('habibi'), findsNothing);
    expect(find.text('Cancel'), findsOneWidget);
    expect(tester.widget<TextField>(_field).controller!.text, 'Omar Farouk');
  });

  testWidgets(
    'Save is off until there is a name, and off again for blank input',
    (tester) async {
      await _Harness(tester).open(onSave: (n) async => n, playful: true);
      expect(
        tester.widget<ElevatedButton>(_button('Save my name')).onPressed,
        isNull,
      );

      await tester.enterText(_field, '   ');
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(_button('Save my name')).onPressed,
        isNull,
      );

      await tester.enterText(_field, 'Khadija');
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(_button('Save my name')).onPressed,
        isNotNull,
      );
    },
  );

  testWidgets('Save is off until the prefilled name is actually changed', (
    tester,
  ) async {
    await _Harness(tester).open(onSave: (n) async => n, initialName: 'Bilal');
    expect(tester.widget<ElevatedButton>(_button('Save')).onPressed, isNull);

    await tester.enterText(_field, 'Bilal Habashi');
    await tester.pump();
    expect(tester.widget<ElevatedButton>(_button('Save')).onPressed, isNotNull);
  });

  testWidgets('a rename can be saved blank to put the default back', (
    tester,
  ) async {
    String? sent;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: NameSheet(
            title: 'Rename account',
            initialName: 'Everyday',
            allowEmpty: true,
            onSave: (n) async {
              sent = n;
              return 'Plaid Checking';
            },
          ),
        ),
      ),
    );

    expect(find.text('Rename account'), findsOneWidget);
    await tester.enterText(_field, '');
    await tester.pump();
    final save = find.widgetWithText(ElevatedButton, 'Save');
    expect(tester.widget<ElevatedButton>(save).onPressed, isNotNull);

    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(sent, '');
  });

  testWidgets('saves the trimmed text and resolves to what the server stored', (
    tester,
  ) async {
    final h = _Harness(tester);
    String? sent;
    await h.open(
      playful: true,
      // The server may normalise further than the client did.
      onSave: (n) async {
        sent = n;
        return 'Yusuf Ibn Yaqub';
      },
    );

    await tester.enterText(_field, '  Yusuf   Ibn Yaqub ');
    await tester.pump();
    await tester.tap(_button('Save my name'));
    await tester.pumpAndSettle();

    expect(sent, 'Yusuf   Ibn Yaqub');
    expect(h.result, 'Yusuf Ibn Yaqub');
    expect(h.resolved, isTrue);
    expect(find.text('Salaam… and you are?'), findsNothing);
  });

  testWidgets('the keyboard\'s done key saves too', (tester) async {
    final h = _Harness(tester);
    await h.open(onSave: (n) async => n, playful: true);

    await tester.enterText(_field, 'Hamza');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(h.result, 'Hamza');
  });

  testWidgets('a failed save keeps the sheet open with the typing intact', (
    tester,
  ) async {
    final h = _Harness(tester);
    await h.open(
      onSave: (_) async => throw Exception('offline'),
      playful: true,
    );

    await tester.enterText(_field, 'Salma');
    await tester.pump();
    await tester.tap(_button('Save my name'));
    await tester.pumpAndSettle();

    expect(h.resolved, isFalse);
    expect(find.text('Salaam… and you are?'), findsOneWidget);
    expect(tester.widget<TextField>(_field).controller!.text, 'Salma');
    expect(
      find.text("Couldn't save your name. Please try again."),
      findsOneWidget,
    );
    // Let the toast's auto-dismiss finish so no timer outlives the test.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(kTopToastExitDuration);
    // And it can be retried.
    expect(
      tester.widget<ElevatedButton>(_button('Save my name')).onPressed,
      isNotNull,
    );
  });

  testWidgets('while saving, the form is locked so it cannot be sent twice', (
    tester,
  ) async {
    final h = _Harness(tester);
    var calls = 0;
    final gate = Completer<String>();
    await h.open(
      playful: true,
      onSave: (n) {
        calls++;
        return gate.future;
      },
    );

    await tester.enterText(_field, 'Ruqayyah');
    await tester.pump();
    await tester.tap(_button('Save my name'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<TextField>(_field).enabled, isFalse);
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNull,
    );

    gate.complete('Ruqayyah');
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(h.result, 'Ruqayyah');
  });

  testWidgets(
    'dismissing resolves to null — abandon, not "set it to nothing"',
    (tester) async {
      final h = _Harness(tester);
      var saved = false;
      await h.open(
        playful: true,
        onSave: (n) async {
          saved = true;
          return n;
        },
      );

      await tester.tap(find.text('Maybe later, inshaAllah'));
      await tester.pumpAndSettle();

      expect(h.resolved, isTrue);
      expect(h.result, isNull);
      expect(saved, isFalse);
    },
  );

  testWidgets('a name is capped at the length the server accepts', (
    tester,
  ) async {
    await _Harness(tester).open(onSave: (n) async => n, playful: true);

    await tester.enterText(_field, 'x' * (kMaxNameLength + 20));
    await tester.pump();

    expect(
      tester.widget<TextField>(_field).controller!.text.length,
      kMaxNameLength,
    );
  });
}
