import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nafia/services/persistent_http_client.dart';

void main() {
  test('close() does not close the client underneath, so it can be reused', () async {
    var inner = _CloseTrackingClient(MockClient((_) async => http.Response('ok', 200)));
    final client = PersistentHttpClient(inner: inner);

    // The top-level http.get/post helpers close the client they were given after every call.
    final first = await client.get(Uri.parse('https://example.test/a'));
    client.close();
    final second = await client.get(Uri.parse('https://example.test/b'));

    expect(first.statusCode, 200);
    expect(second.statusCode, 200);
    expect(inner.closed, isFalse);
  });

  test('a request that never answers fails with TimeoutException after the timeout', () async {
    final hang = Completer<http.Response>();
    final client = PersistentHttpClient(
      inner: MockClient((_) => hang.future),
      timeout: const Duration(milliseconds: 50),
    );

    await expectLater(
      client.get(Uri.parse('https://example.test/slow')),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('a request that answers in time is untouched by the timeout', () async {
    final client = PersistentHttpClient(
      inner: MockClient((r) async => http.Response(r.url.path, 201)),
      timeout: const Duration(seconds: 5),
    );

    final res = await client.post(Uri.parse('https://example.test/ok'), body: 'x');

    expect(res.statusCode, 201);
    expect(res.body, '/ok');
  });
}

class _CloseTrackingClient extends http.BaseClient {
  _CloseTrackingClient(this._inner);
  final http.Client _inner;
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => _inner.send(request);

  @override
  void close() {
    closed = true;
    _inner.close();
  }
}
