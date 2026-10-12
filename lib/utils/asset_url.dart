import '../config/app_config.dart';

/// A server-relative asset path (`/api/charities/7/icon`) as a full URL on the API host; anything
/// already absolute (or empty) is returned as it came.
///
/// Charity icons and banners are served by the API from its private bucket, and the API sends their
/// path rather than a host it may not know it is reached on (a proxy, a tunnel in development).
String? resolveAssetUrl(String? url) {
  if (url == null || url.isEmpty) return url;
  if (url.startsWith('/')) return '${AppConfig.baseUrl}$url';
  return url;
}
