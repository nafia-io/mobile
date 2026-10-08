import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/widgets/goal_icon.dart';

Goal _goal({String? icon, String emoji = '🕋'}) => Goal(
  id: 'g',
  userId: 'u',
  name: 'Hajj',
  emoji: emoji,
  targetAmount: 100,
  allocationPercent: 0,
  priority: 1,
  initialAmount: 0,
  currentAmount: 0,
  flowAmount: 0,
  confirmedAmount: 0,
  totalSpent: 0,
  createdAt: 0,
  icon: icon,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every goal icon is bundled and uses only what Figma and Flutter both render', () async {
    for (final i in GoalIcon.values) {
      final svg = await rootBundle.loadString(i.asset);
      expect(svg, contains('currentColor'), reason: '${i.slug} must theme');
      for (final banned in ['<filter', '<mask', '<text', '<style', 'stroke-dasharray']) {
        expect(svg, isNot(contains(banned)), reason: '${i.slug}: $banned');
      }
      expect(svg, isNot(contains(RegExp(r'(?<!url\()#[0-9a-fA-F]{3,8}\b'))), reason: '${i.slug} hard-codes a hex');
    }
  });

  test('the app and the server offer exactly the same icons', () {
    final kt = File('../api/src/main/kotlin/io/nafia/service/GoalIcons.kt');
    if (!kt.existsSync()) return; // the app repo checked out on its own
    final server = RegExp(r'"([a-z_]+)"').allMatches(kt.readAsStringSync()).map((m) => m.group(1)!).toSet();
    expect(GoalIcon.values.map((i) => i.slug).toSet(), server);
  });

  test('ten Islamic and fourteen everyday icons, none repeated', () {
    expect(GoalIcon.islamicIcons.length, 10);
    expect(GoalIcon.everydayIcons.length, 14);
    expect(GoalIcon.values.map((i) => i.slug).toSet().length, 24);
  });

  test('an unknown or missing slug is not an icon', () {
    expect(GoalIcon.fromSlug('hajj'), GoalIcon.hajj);
    expect(GoalIcon.fromSlug('debt_free'), GoalIcon.debtFree);
    expect(GoalIcon.fromSlug('from-the-future'), isNull);
    expect(GoalIcon.fromSlug(null), isNull);
  });

  testWidgets('a goal with an icon shows it, and one without shows its emoji', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Column(
          children: [
            GoalIconBadge.forGoal(_goal(icon: 'hajj'), key: const Key('icon')),
            GoalIconBadge.forGoal(_goal(icon: null), key: const Key('emoji')),
            GoalIconBadge.forGoal(_goal(icon: 'from-the-future'), key: const Key('unknown')),
          ],
        ),
      ),
    );
    expect(find.descendant(of: find.byKey(const Key('icon')), matching: find.byType(GoalGlyph)), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('emoji')), matching: find.text('🕋')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('unknown')), matching: find.text('🕋')), findsOneWidget);
  });
}
