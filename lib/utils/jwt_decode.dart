import 'dart:convert';

/// Decodes the payload (claims) segment of a JWT without verifying its
/// signature. The token was already verified server-side; this is purely for
/// reading identity claims (email, name) client-side to avoid an extra
/// round trip. Returns null if the token is malformed.
Map<String, dynamic>? decodeJwtPayload(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final normalized = base64Url.normalize(parts[1]);
    final decoded = utf8.decode(base64Url.decode(normalized));
    return jsonDecode(decoded) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}
