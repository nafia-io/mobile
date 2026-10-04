import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/screens/category_editor_screen.dart';
import 'package:nafia/widgets/save_bar.dart';

class _RecordingCategories extends CategoriesNotifier {
  final created = <({String name, String? color, List<String> subs})>[];

  @override
  CategoriesState build() => const CategoriesState(
    categories: [
      Category(
        id: 'charity',
        name: 'Charity',
        icon: 'volunteer_activism',
        color: '#C4962A',
        sadaqah: true,
      ),
    ],
  );

  @override
  Future<Category> createCategory({
    required String name,
    String? color,
    List<String> subcategoryIds = const [],
  }) async {
    created.add((name: name, color: color, subs: subcategoryIds));
    return Category(id: 'uc_1', name: name, color: color, builtin: false);
  }
}

Future<_RecordingCategories> _open(WidgetTester tester, {String? id}) async {
  final notifier = _RecordingCategories();
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold()),
      GoRoute(
        path: '/edit',
        builder: (_, _) => CategoryEditorScreen(categoryId: id),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [categoriesConfigProvider.overrideWith(() => notifier)],
      child: MaterialApp.router(theme: NafiaTheme.light, routerConfig: router),
    ),
  );
  router.push('/edit');
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return notifier;
}

void main() {
  testWidgets(
    'a category is a name and a colour — no icon picker, no sadaqah or ignore switch',
    (tester) async {
      await _open(tester);

      expect(find.text('NAME'), findsOneWidget);
      expect(find.text('COLOUR'), findsOneWidget);
      expect(find.text('Add subcategories'), findsOneWidget);

      expect(find.text('ICON'), findsNothing);
      expect(find.text('Icon'), findsNothing);
      expect(find.text('Search icons'), findsNothing);
      expect(find.text('Treat as sadaqah'), findsNothing);
      expect(find.text('Ignore by default'), findsNothing);
      expect(find.byType(Switch), findsNothing);
    },
  );

  testWidgets('saving sends just the name and the chosen colour', (
    tester,
  ) async {
    final notifier = await _open(tester);

    // Save stays off until there is a name.
    expect(tester.widget<SaveBar>(find.byType(SaveBar)).enabled, isFalse);

    await tester.enterText(find.byType(TextField), '  Halal Groceries ');
    await tester.pump();
    expect(find.text('Halal Groceries'), findsWidgets); // the live preview
    expect(tester.widget<SaveBar>(find.byType(SaveBar)).enabled, isTrue);

    await tester.tap(find.byType(SaveBar));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(notifier.created, hasLength(1));
    expect(notifier.created.single.name, 'Halal Groceries');
    expect(notifier.created.single.color, '#1D4ED8'); // the first swatch
    expect(notifier.created.single.subs, isEmpty);
  });

  testWidgets('editing a built-in shows it as built-in, with no delete', (
    tester,
  ) async {
    await _open(tester, id: 'charity');

    expect(find.text('Built-in category'), findsOneWidget);
    expect(find.text('Delete category'), findsNothing);
    expect(find.text("What's in this category"), findsOneWidget);
  });
}
