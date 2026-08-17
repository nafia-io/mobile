import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/utils/jwt_decode.dart';

/// Builds a syntactically valid (unsigned) JWT with the given payload, matching
/// the header.payload.signature shape the decoder expects.
String _fakeJwt(Map<String, dynamic> payload) {
  String segment(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${segment({
        'alg': 'HS256',
      })}.${segment(payload)}.signature';
}

void main() {
  group('decodeJwtPayload', () {
    test('decodes claims from a well-formed token', () {
      final token = _fakeJwt({
        'userId': 'user-123',
        'email': 'ahmad@example.com',
        'name': 'Ahmad Al-Rashidi',
      });

      final claims = decodeJwtPayload(token);

      expect(claims, isNotNull);
      expect(claims!['userId'], 'user-123');
      expect(claims['email'], 'ahmad@example.com');
      expect(claims['name'], 'Ahmad Al-Rashidi');
    });

    test('decodes a payload missing base64 padding', () {
      // Payloads aren't always a multiple of 4 chars; base64Url requires padding
      // to be restored before decoding.
      final token = _fakeJwt({'email': 'a@b.co'});

      final claims = decodeJwtPayload(token);

      expect(claims!['email'], 'a@b.co');
    });

    test('returns null for a token with the wrong number of segments', () {
      expect(decodeJwtPayload('not-a-jwt'), isNull);
    });

    test('returns null for malformed base64 in the payload segment', () {
      expect(decodeJwtPayload('header.!!!not-base64!!!.sig'), isNull);
    });

    test('returns null for an empty string', () {
      expect(decodeJwtPayload(''), isNull);
    });
  });
}
