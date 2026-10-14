import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nafia/services/api_exception.dart';

void main() {
  http.Response res(int status, String body) => http.Response(body, status);

  test('carries the status and the server\'s own words', () {
    final e = ApiException.fromResponse(
      res(409, '{"error":"That budget already exists"}'),
      'createBudget failed',
    );

    expect(e.statusCode, 409);
    expect(e.message, 'That budget already exists');
    expect(e.toString(), 'That budget already exists');
  });

  test('falls back to the caller\'s sentence when the body has no error', () {
    final e = ApiException.fromResponse(res(500, '{"detail":"x"}'), 'fetchTags failed');

    expect(e.statusCode, 500);
    expect(e.message, 'fetchTags failed');
  });

  test('a body that is not JSON never reaches the message', () {
    final e = ApiException.fromResponse(
      res(502, '<html><body>Bad gateway</body></html>'),
      'fetchTags failed',
    );

    expect(e.toString(), 'fetchTags failed');
    expect(e.toString(), isNot(contains('<html>')));
  });

  test('an error field that is not a string is ignored', () {
    final e = ApiException.fromResponse(res(400, '{"error":{"nested":true}}'), 'saveRule failed');

    expect(e.message, 'saveRule failed');
  });

  test('is still an Exception, so existing catch clauses keep working', () {
    expect(ApiException.fromResponse(res(500, ''), 'x'), isA<Exception>());
  });
}
