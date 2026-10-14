import 'dart:convert';

import 'package:http/http.dart' as http;

/// The server answered with a status the app did not expect.
///
/// [message] is the server's own `error` text when it sent one, otherwise the sentence the call
/// site chose, so showing [toString] is always safe. Branch on [statusCode], not on text.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  factory ApiException.fromResponse(http.Response res, String fallback) =>
      ApiException(_serverMessage(res.body) ?? fallback, statusCode: res.statusCode);

  final String message;
  final int? statusCode;

  @override
  String toString() => message;

  static String? _serverMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is String && error.trim().isNotEmpty) return error;
      }
    } catch (_) {}
    return null;
  }
}
