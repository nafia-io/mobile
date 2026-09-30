/// True when a response indicates the backend rejected an *authenticated*
/// request's JWT — a mid-session expiry or invalidation — as opposed to an
/// anonymous 401/403 from an endpoint that never had a token to begin with
/// (e.g. a failed login, or a rejected Google/password sign-in). Only a
/// request that actually attached a Bearer token qualifies, so this never
/// fires for the public `/auth/...` endpoints.
bool isSessionExpiredResponse(
  int statusCode,
  Map<String, String>? requestHeaders,
) {
  if (statusCode != 401 && statusCode != 403) return false;
  return requestHeaders?.containsKey('Authorization') ?? false;
}
