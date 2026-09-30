import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/rule.dart';

void main() {
  group('RuleActions.linkGoal', () {
    test('a goal-only action is not empty', () {
      expect(const RuleActions(linkGoal: 'goal-1').isEmpty, isFalse);
      expect(const RuleActions().isEmpty, isTrue);
    });

    test('round-trips through JSON', () {
      const actions = RuleActions(setCategory: 'dining', linkGoal: 'goal-1');
      final back = RuleActions.fromJson(actions.toJson());
      expect(back.linkGoal, 'goal-1');
      expect(back.setCategory, 'dining');
    });

    test(
      'is omitted from the payload when unset, so an older server never sees the key',
      () {
        expect(
          const RuleActions(
            setCategory: 'dining',
          ).toJson().containsKey('linkGoal'),
          isFalse,
        );
      },
    );

    test('a payload from before goals existed parses with no goal', () {
      expect(RuleActions.fromJson({'setCategory': 'dining'}).linkGoal, isNull);
    });

    test('copyWith can set and explicitly clear it', () {
      const base = RuleActions(setCategory: 'dining');
      final linked = base.copyWith(linkGoal: 'goal-1');
      expect(linked.linkGoal, 'goal-1');
      expect(linked.setCategory, 'dining');
      expect(linked.copyWith(clearGoal: true).linkGoal, isNull);
      // An unrelated edit must not drop it.
      expect(linked.copyWith(setSadaqah: true).linkGoal, 'goal-1');
    });
  });
}
