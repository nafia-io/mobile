import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/name_prompt_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('shouldAskForName', () {
    test('asks someone with no name who has not been asked', () {
      expect(shouldAskForName(displayName: null, alreadyAsked: false), isTrue);
    });

    test('a blank or whitespace-only name counts as no name', () {
      expect(shouldAskForName(displayName: '', alreadyAsked: false), isTrue);
      expect(
        shouldAskForName(displayName: '  \t', alreadyAsked: false),
        isTrue,
      );
    });

    test('never asks again once asked — a dismissal is an answer', () {
      expect(shouldAskForName(displayName: null, alreadyAsked: true), isFalse);
    });

    test('never asks someone who already has a name, e.g. from Google', () {
      expect(
        shouldAskForName(displayName: 'Aisha Rahman', alreadyAsked: false),
        isFalse,
      );
    });
  });

  group('NamePromptService', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('is not asked until marked, and stays asked', () async {
      expect(await NamePromptService.hasBeenAsked('u1'), isFalse);
      await NamePromptService.markAsked('u1');
      expect(await NamePromptService.hasBeenAsked('u1'), isTrue);
    });

    test(
      'is per account — a second account on the device is asked too',
      () async {
        await NamePromptService.markAsked('u1');
        expect(await NamePromptService.hasBeenAsked('u2'), isFalse);
      },
    );
  });
}
