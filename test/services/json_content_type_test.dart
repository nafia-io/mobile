import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/api_service.dart';

void main() {
  // A body sent without Content-Type makes the http package default to text/plain,
  // which Ktor's ContentNegotiation rejects with 415 — a failure that reads like a
  // missing route rather than a malformed request. This shipped once already.
  group('withJsonContentTypeForTest', () {
    test('adds application/json when a body is present', () {
      final headers = withJsonContentTypeForTest({
        'Authorization': 'Bearer t',
      }, '{}');

      expect(headers!['Content-Type'], 'application/json');
      expect(headers['Authorization'], 'Bearer t');
    });

    test('adds it even when the caller passed no headers at all', () {
      expect(
        withJsonContentTypeForTest(null, '{}')?['Content-Type'],
        'application/json',
      );
    });

    test(
      'leaves a bodyless request untouched, so GET-like calls are unaffected',
      () {
        expect(
          withJsonContentTypeForTest({'Authorization': 'Bearer t'}, null),
          {'Authorization': 'Bearer t'},
        );
      },
    );

    test('never overrides a Content-Type the caller set deliberately', () {
      final headers = withJsonContentTypeForTest({
        'Content-Type': 'application/x-www-form-urlencoded',
      }, 'a=b');

      expect(headers!['Content-Type'], 'application/x-www-form-urlencoded');
    });

    test('does not mutate the caller\'s map', () {
      final original = {'Authorization': 'Bearer t'};
      withJsonContentTypeForTest(original, '{}');

      expect(original.containsKey('Content-Type'), isFalse);
    });
  });
}
