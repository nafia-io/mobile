import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/session_expiry_detection.dart';

void main() {
  group('isSessionExpiredResponse', () {
    test('401 with an Authorization header is a session expiry', () {
      expect(
        isSessionExpiredResponse(401, {'Authorization': 'Bearer abc'}),
        isTrue,
      );
    });

    test('403 with an Authorization header is a session expiry', () {
      expect(
        isSessionExpiredResponse(403, {'Authorization': 'Bearer abc'}),
        isTrue,
      );
    });

    test(
      '401 with no Authorization header is a plain auth failure (e.g. failed login)',
      () {
        expect(
          isSessionExpiredResponse(401, {'Content-Type': 'application/json'}),
          isFalse,
        );
      },
    );

    test('401 with null headers is not a session expiry', () {
      expect(isSessionExpiredResponse(401, null), isFalse);
    });

    test('200 with an Authorization header is not a session expiry', () {
      expect(
        isSessionExpiredResponse(200, {'Authorization': 'Bearer abc'}),
        isFalse,
      );
    });

    test('404 with an Authorization header is not a session expiry', () {
      expect(
        isSessionExpiredResponse(404, {'Authorization': 'Bearer abc'}),
        isFalse,
      );
    });

    // Regression guard: the subscription gate returns 402, and this function is one
    // keystroke away from `statusCode >= 401`. A 402 must never trigger a logout.
    test('402 with an Authorization header is NOT a session expiry', () {
      expect(
        isSessionExpiredResponse(402, {'Authorization': 'Bearer abc'}),
        isFalse,
      );
    });
  });
}
