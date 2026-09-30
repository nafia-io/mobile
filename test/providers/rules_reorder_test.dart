import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/rule.dart';
import 'package:nafia/providers/rules_provider.dart';

Rule _rule(String id, int priority) => Rule(
  id: id,
  name: id,
  priority: priority,
  enabled: true,
  condition: const RuleCondition(
    conditions: [
      ConditionLeaf(field: RuleField.text, op: RuleOp.contains, value: 'x'),
    ],
  ),
  actions: const RuleActions(setCategory: 'dining'),
);

void main() {
  group('reorderedWithPriorities', () {
    test('returns rules in the given order with dense 0..n-1 priorities', () {
      final rules = [_rule('a', 0), _rule('b', 1), _rule('c', 2)];
      final out = reorderedWithPriorities(rules, ['c', 'a', 'b']);
      expect(out.map((r) => r.id), ['c', 'a', 'b']);
      expect(out.map((r) => r.priority), [0, 1, 2]);
    });

    test('appends any rule not named in the id list', () {
      final rules = [_rule('a', 0), _rule('b', 1), _rule('c', 2)];
      final out = reorderedWithPriorities(rules, ['c', 'a']);
      expect(out.map((r) => r.id), ['c', 'a', 'b']);
      expect(out.map((r) => r.priority), [0, 1, 2]);
    });
  });

  Future<RulesNotifier> makeNotifier(
    ProviderContainer c, {
    required List<Rule> initial,
    Future<void> Function(List<String>)? reorderApi,
    Future<List<Rule>> Function()? fetchApi,
  }) async {
    final n = c.read(rulesProvider.notifier);
    n.fetchApi = fetchApi ?? () async => initial;
    n.reorderApi = reorderApi ?? (_) async {};
    // Let the auto-fetch scheduled in build() settle before the test drives it.
    await pumpEventQueue();
    n.state = RulesState(rules: initial, isLoading: false);
    return n;
  }

  test(
    'applies the new order optimistically before the network call resolves',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final completer = Completer<void>();
      final n = await makeNotifier(
        container,
        initial: [_rule('a', 0), _rule('b', 1), _rule('c', 2)],
        reorderApi: (_) => completer.future,
      );

      final pending = n.reorder(['c', 'a', 'b']);

      // State already reflects the drop, though the request hasn't come back.
      expect(container.read(rulesProvider).ordered.map((r) => r.id), [
        'c',
        'a',
        'b',
      ]);

      completer.complete();
      expect(await pending, isTrue);
      expect(container.read(rulesProvider).ordered.map((r) => r.id), [
        'c',
        'a',
        'b',
      ]);
    },
  );

  test(
    'a burst of drags collapses to one network call carrying the final order',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final calls = <List<String>>[];
      final n = await makeNotifier(
        container,
        initial: [_rule('a', 0), _rule('b', 1), _rule('c', 2)],
        reorderApi: (ids) async {
          calls.add(ids);
          await Future<void>.delayed(const Duration(milliseconds: 5));
        },
      );

      final f1 = n.reorder(['b', 'a', 'c']);
      final f2 = n.reorder(['b', 'c', 'a']);
      final f3 = n.reorder(['c', 'b', 'a']);
      await Future.wait([f1, f2, f3]);

      expect(calls, [
        ['c', 'b', 'a'],
      ]);
      expect(container.read(rulesProvider).ordered.map((r) => r.id), [
        'c',
        'b',
        'a',
      ]);
    },
  );

  test(
    'a failed final send resyncs to server truth and reports failure',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // The server still holds the original order.
      final serverOrder = [_rule('a', 0), _rule('b', 1), _rule('c', 2)];
      final n = await makeNotifier(
        container,
        initial: [_rule('a', 0), _rule('b', 1), _rule('c', 2)],
        reorderApi: (_) async => throw Exception('offline'),
        fetchApi: () async => serverOrder,
      );

      final seqBefore = container.read(rulesProvider).reorderRevertSeq;
      final ok = await n.reorder(['c', 'b', 'a']);

      expect(ok, isFalse);
      expect(container.read(rulesProvider).ordered.map((r) => r.id), [
        'a',
        'b',
        'c',
      ]);
      expect(container.read(rulesProvider).error, isNotNull);
      // The screen keys its slide-back animation off this counter.
      expect(
        container.read(rulesProvider).reorderRevertSeq,
        greaterThan(seqBefore),
      );
    },
  );

  test('a successful reorder never bumps the revert counter', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final n = await makeNotifier(
      container,
      initial: [_rule('a', 0), _rule('b', 1), _rule('c', 2)],
    );

    final seqBefore = container.read(rulesProvider).reorderRevertSeq;
    await n.reorder(['c', 'b', 'a']);
    expect(container.read(rulesProvider).reorderRevertSeq, seqBefore);
  });
}
