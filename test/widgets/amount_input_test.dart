import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/amount_input.dart';

void main() {
  group('what can be typed', () {
    String typed(String text, {int maxDecimals = 2}) =>
        AmountTextFormatter(maxDecimals: maxDecimals)
            .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length)))
            .text;

    test('digits and one point, two decimals', () {
      expect(typed('1200.50'), '1200.50');
      expect(typed('12a3'), '123');
      expect(typed('1.2.3'), '1.23');
      expect(typed('12.345'), '12.34');
      expect(typed('.5'), '.5');
    });

    test('no leading zeros, but 0.5 stays', () {
      expect(typed('007'), '7');
      expect(typed('0.5'), '0.5');
      expect(typed('0'), '0');
      expect(typed('00'), '0');
    });

    test('a decimal comma is a point, and grouping commas are dropped', () {
      expect(typed('12,5'), '12.5');
      expect(typed('1,200'), '1200');
      expect(typed('1,200.50'), '1200.50');
      expect(typed('1,200,000'), '1200000');
    });

    test('a currency with no minor unit takes no decimals', () {
      expect(typed('1200.50', maxDecimals: 0), '1200');
    });

    test('the caret keeps its place, less what was removed before it', () {
      const f = AmountTextFormatter();
      final v = f.formatEditUpdate(
        const TextEditingValue(text: '12', selection: TextSelection.collapsed(offset: 2)),
        const TextEditingValue(text: '1a2', selection: TextSelection.collapsed(offset: 2)),
      );
      expect(v.text, '12');
      expect(v.selection.baseOffset, 1);
    });
  });

  group('reading and writing numbers', () {
    test('parse understands what the field allows', () {
      expect(AmountInput.parse('1200.5'), 1200.5);
      expect(AmountInput.parse('12,5'), 12.5);
      expect(AmountInput.parse('1,200.50'), 1200.5);
      expect(AmountInput.parse(''), isNull);
      expect(AmountInput.parse('.'), isNull);
      expect(AmountInput.parse(null), isNull);
    });

    test('format drops a needless ".0" and trailing zeros', () {
      expect(AmountInput.format(5000), '5000');
      expect(AmountInput.format(12.5), '12.5');
      expect(AmountInput.format(12.05), '12.05');
      expect(AmountInput.format(null), '');
    });
  });

  Widget host(Widget child) => MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(body: Padding(padding: const EdgeInsets.all(24), child: Center(child: child))),
  );

  group('hero', () {
    testWidgets('has no background of its own, so nothing grows with the number', (tester) async {
      await tester.pumpWidget(host(const AmountInput(style: AmountInputStyle.hero, currencyCode: 'USD')));
      final decoration = tester.widget<TextField>(find.byType(TextField)).decoration!;
      expect(decoration.filled, isFalse, reason: 'the theme fills every field; here that fill would be as wide as the digits');
      expect(decoration.border, InputBorder.none);
      // And the digits take no space beyond themselves.
      await tester.enterText(find.byType(TextField), '1');
      await tester.pump();
      final small = tester.getSize(find.byType(TextField)).width;
      await tester.enterText(find.byType(TextField), '1234567');
      await tester.pump();
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(small));
    });

    testWidgets('reports the number, and shrinks the type for a long one', (tester) async {
      double? last;
      await tester.pumpWidget(host(AmountInput(style: AmountInputStyle.hero, currencyCode: 'USD', onChanged: (v) => last = v)));
      double size() => tester.widget<TextField>(find.byType(TextField)).style!.fontSize!;
      await tester.enterText(find.byType(TextField), '5000');
      expect(last, 5000);
      final short = size();
      await tester.enterText(find.byType(TextField), '123456789012');
      await tester.pump();
      expect(size(), lessThan(short));
      await tester.enterText(find.byType(TextField), '');
      expect(last, isNull);
    });

    testWidgets('shows the code, not a chip, when the currency cannot be changed', (tester) async {
      await tester.pumpWidget(host(const AmountInput(style: AmountInputStyle.hero, currencyCode: 'usd')));
      expect(find.text('USD'), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
    });

    testWidgets('the currency chip opens the sheet, and a pick is reported', (tester) async {
      String? picked;
      await tester.pumpWidget(host(AmountInput(
        style: AmountInputStyle.hero,
        currencyCode: 'USD',
        onCurrencyChanged: (c) => picked = c,
      )));
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);
      await tester.tap(find.text('USD'));
      await tester.pumpAndSettle();
      expect(find.text('British Pound'), findsOneWidget);
      await tester.tap(find.text('British Pound'));
      await tester.pumpAndSettle();
      expect(picked, 'GBP');
    });
  });

  group('field', () {
    testWidgets('the symbol is in front, and the field is filled and borderless', (tester) async {
      await tester.pumpWidget(host(const AmountInput(currencyCode: 'USD', hint: '0.00')));
      expect(find.text(r'$ '), findsOneWidget);
      expect(find.text('0.00'), findsOneWidget);
      final d = tester.widget<TextField>(find.byType(TextField)).decoration!;
      expect(d.filled, isTrue);
      expect((d.enabledBorder! as OutlineInputBorder).borderSide, BorderSide.none);
    });

    testWidgets('no currency means a bare number: no symbol, no chip', (tester) async {
      await tester.pumpWidget(host(AmountInput(onChanged: (_) {}, onCurrencyChanged: (_) {})));
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).decoration!.prefixIcon, isNull);
    });

    testWidgets('a validator makes it a form field, and its message shows', (tester) async {
      final key = GlobalKey<FormState>();
      await tester.pumpWidget(host(Form(
        key: key,
        child: AmountInput(currencyCode: 'USD', validator: (d) => d == null || d <= 0 ? 'Enter a value' : null),
      )));
      expect(find.byType(TextFormField), findsOneWidget);
      expect(key.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('Enter a value'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '10');
      expect(key.currentState!.validate(), isTrue);
    });

    testWidgets('without one it is a plain text field carrying its key', (tester) async {
      await tester.pumpWidget(host(const AmountInput(currencyCode: 'USD', fieldKey: Key('amt'))));
      expect(tester.widget<TextField>(find.byKey(const Key('amt'))), isA<TextField>());
    });

    testWidgets('a figure set from outside is written in; typing is left alone', (tester) async {
      Widget build(double? initial) => host(AmountInput(currencyCode: 'USD', initial: initial));
      await tester.pumpWidget(build(100));
      expect(find.text('100'), findsOneWidget);
      await tester.pumpWidget(build(250));
      expect(find.text('250'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '12.');
      await tester.pumpWidget(build(12));
      expect(find.text('12.'), findsOneWidget, reason: 'what is typed is the same number, so it is not rewritten under the caret');
    });

    testWidgets('invalid draws the error outline without a message', (tester) async {
      await tester.pumpWidget(host(const AmountInput(currencyCode: 'USD', compact: true, invalid: true)));
      final d = tester.widget<TextField>(find.byType(TextField)).decoration!;
      expect((d.enabledBorder! as OutlineInputBorder).borderSide.width, 1);
      expect((d.enabledBorder! as OutlineInputBorder).borderSide, isNot(BorderSide.none));
    });
  });
}
