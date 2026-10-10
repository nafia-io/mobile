import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/widgets/categories/category_picker_sheet.dart';

const _categories = [
  Category(id: 'uc_1', name: 'Halal Groceries', builtin: false),
  Category(id: 'groceries', name: 'Groceries'),
  Category(id: 'dining', name: 'Dining'),
];

/// The picker reads its list from [categoriesConfigProvider], not a param.
class _StubCategories extends CategoriesNotifier {
  _StubCategories(this._current);
  CategoriesState _current;

  @override
  CategoriesState build() => _current;

  void add(Category c) {
    _current = CategoriesState(categories: [..._current.categories, c]);
    state = _current;
  }
}

void main() {
  Widget wrap(Widget home, {List<Category> categories = _categories}) =>
      ProviderScope(
        overrides: [
          categoriesConfigProvider.overrideWith(
            () => _StubCategories(CategoriesState(categories: categories)),
          ),
        ],
        child: MaterialApp(theme: NafiaTheme.light, home: home),
      );

  Widget opener(void Function(BuildContext) onPressed) => Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => onPressed(context),
          child: const Text('open'),
        ),
      ),
    ),
  );

  testWidgets(
    'is one flat list with no group titles, the categories you made first',
    (tester) async {
      await tester.pumpWidget(wrap(opener((c) => showCategoryPickerSheet(c))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('YOUR CATEGORIES'), findsNothing);
      expect(find.text('BUILT-IN'), findsNothing);
      expect(find.text('Halal Groceries'), findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('Dining'), findsOneWidget);
      expect(find.text('Yours'), findsOneWidget);
      final custom = tester.getTopLeft(find.text('Halal Groceries')).dy;
      final builtIn = tester.getTopLeft(find.text('Groceries')).dy;
      expect(custom, lessThan(builtIn));
    },
  );

  testWidgets('the current category is checked', (tester) async {
    await tester.pumpWidget(
      wrap(opener((c) => showCategoryPickerSheet(c, selectedId: 'dining'))),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('a "none" row can be offered, and answers with no category', (
    tester,
  ) async {
    CategoryChoice? result;
    await tester.pumpWidget(
      wrap(
        opener((c) async {
          result = await showCategoryChoiceSheet(
            c,
            noneLabel: 'None',
            selectedId: 'dining',
          );
        }),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-option-none')));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.category, isNull);
  });

  testWidgets('tapping a category pops the sheet with that category', (
    tester,
  ) async {
    Category? result;
    await tester.pumpWidget(
      wrap(
        opener((c) async {
          result = await showCategoryPickerSheet(c);
        }),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dining'));
    await tester.pumpAndSettle();

    expect(result?.id, 'dining');
  });

  testWidgets('search narrows the list to matching categories', (tester) async {
    await tester.pumpWidget(wrap(opener((c) => showCategoryPickerSheet(c))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'din');
    await tester.pumpAndSettle();

    expect(find.text('Dining'), findsOneWidget);
    expect(find.text('Groceries'), findsNothing);
    expect(find.text('Halal Groceries'), findsNothing);
  });

  testWidgets(
    'always shows a "New category" action, which becomes "Create <query>" when searching',
    (tester) async {
      await tester.pumpWidget(wrap(opener((c) => showCategoryPickerSheet(c))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('New category'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Widgets');
      await tester.pumpAndSettle();
      expect(find.text('New category'), findsNothing);
      expect(find.text('Create "Widgets"'), findsOneWidget);
    },
  );

  // ── the create-and-return flow ─────────────────────────────────────────────

  Widget routerHarness({
    required void Function(Category?) onResult,
    String? Function()? captureName,
  }) {
    final stub = _StubCategories(
      const CategoriesState(categories: _categories),
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => opener((c) async {
            onResult(
              await showCategoryPickerSheet(c, title: 'Set category to'),
            );
          }),
        ),
        GoRoute(
          path: '/categories/new',
          builder: (context, state) {
            captureName?.call();
            return _FakeEditor(
              name: state.uri.queryParameters['name'],
              onSave: (c) {
                const created = Category(
                  id: 'uc_new',
                  name: 'Widgets',
                  builtin: false,
                );
                stub.add(created);
                c.pop(created);
              },
            );
          },
        ),
      ],
    );
    return ProviderScope(
      overrides: [categoriesConfigProvider.overrideWith(() => stub)],
      child: MaterialApp.router(theme: NafiaTheme.light, routerConfig: router),
    );
  }

  testWidgets(
    'creating a category from the sheet returns it as the picker result',
    (tester) async {
      Category? result;
      var resultSet = false;
      await tester.pumpWidget(
        routerHarness(
          onResult: (c) {
            result = c;
            resultSet = true;
          },
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New category'));
      await tester.pumpAndSettle();

      // We're now on the editor.
      expect(find.text('fake editor'), findsOneWidget);
      await tester.tap(find.text('save'));
      await tester.pumpAndSettle();

      expect(resultSet, isTrue);
      expect(result?.id, 'uc_new');
      // The sheet closed behind it.
      expect(find.text('Set category to'), findsNothing);
    },
  );

  testWidgets('cancelling the editor leaves the sheet open with no result', (
    tester,
  ) async {
    Category? result;
    var resultSet = false;
    await tester.pumpWidget(
      routerHarness(
        onResult: (c) {
          result = c;
          resultSet = true;
        },
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Set category to'), findsOneWidget); // still open
    expect(resultSet, isFalse);
    expect(result, isNull);
  });

  testWidgets('a search query is carried into the editor as the initial name', (
    tester,
  ) async {
    String? seenName;
    await tester.pumpWidget(
      routerHarness(onResult: (_) {}, captureName: () => seenName),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Widgets');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create "Widgets"'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Widgets'), findsOneWidget);
  });
}

class _FakeEditor extends StatelessWidget {
  final String? name;
  final void Function(BuildContext) onSave;

  const _FakeEditor({required this.name, required this.onSave});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('fake editor'),
            TextField(controller: TextEditingController(text: name ?? '')),
            ElevatedButton(
              onPressed: () => onSave(context),
              child: const Text('save'),
            ),
            ElevatedButton(
              onPressed: () => context.pop(),
              child: const Text('cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
