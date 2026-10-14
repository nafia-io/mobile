import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// The one HTTP client the app's requests go through, installed once in `main()` with
/// `http.runWithClient`. It keeps connections open between calls and fails a request that has
/// not been answered within [timeout], which covers connecting and receiving the headers (not a
/// body that stalls afterwards).
///
/// [close] does nothing. The top-level `http.get` / `http.post` helpers close the client they are
/// given after every request, and that would close the shared pool.
class PersistentHttpClient extends http.BaseClient {
  PersistentHttpClient({http.Client? inner, this.timeout = const Duration(seconds: 30)})
    : _inner =
          inner ??
          IOClient(
            HttpClient()
              ..connectionTimeout = const Duration(seconds: 15)
              ..idleTimeout = const Duration(seconds: 60),
          );

  final http.Client _inner;
  final Duration timeout;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request).timeout(timeout);

  @override
  void close() {}
}
