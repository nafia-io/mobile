import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/budget.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final String? userId;
  final List<CategoryInfo> categories;
  final Map<String, String> categoryNames;

  const AuthState({
    required this.status,
    this.userId,
    this.categories = const [],
    this.categoryNames = const {},
  });

  static AuthState initial() => const AuthState(status: AuthStatus.unknown);
  bool get isAuthenticated => status == AuthStatus.authenticated;
}

class AuthNotifier extends AsyncNotifier<AuthState> {
  @override
  Future<AuthState> build() async => _checkSession();

  /// Validates the stored token. On success, caches categories (1-week TTL).
  /// On network/server error, falls back to cached state rather than logging out.
  Future<AuthState> _checkSession() async {
    final token = await AuthService.getToken();
    if (token == null) return const AuthState(status: AuthStatus.unauthenticated);
    try {
      final session = await ApiService.validateSession();
      if (session != null) {
        final (userId, freshCategories, freshNames) = session;
        final cached = await AuthService.getCachedCategories();
        final cachedNames = await AuthService.getCachedCategoryNames();
        final categories = freshCategories.isNotEmpty
            ? freshCategories
            : (cached ?? const []);
        final categoryNames = freshNames.isNotEmpty
            ? freshNames
            : (cachedNames ?? const {});
        if (freshCategories.isNotEmpty) {
          await AuthService.saveCategories(freshCategories);
        }
        if (freshNames.isNotEmpty) {
          await AuthService.saveCategoryNames(freshNames);
        }
        return AuthState(
          status: AuthStatus.authenticated,
          userId: userId,
          categories: categories,
          categoryNames: categoryNames,
        );
      }
      // session == null means the server explicitly rejected the token (401/403).
      await AuthService.clearToken();
      await AuthService.clearCategories();
      return const AuthState(status: AuthStatus.unauthenticated);
    } on SocketException catch (_) {
      // Network unreachable — trust the stored token and use cached categories.
      return await _buildFromCache();
    } catch (_) {
      // Server error (5xx) or unexpected issue — same: use cache, don't log out.
      return await _buildFromCache();
    }
  }

  Future<AuthState> _buildFromCache() async {
    final cached = await AuthService.getCachedCategories();
    final cachedNames = await AuthService.getCachedCategoryNames();
    return AuthState(
      status: AuthStatus.authenticated,
      categories: cached ?? const [],
      categoryNames: cachedNames ?? const {},
    );
  }

  /// Re-fetches session data (including categoryNames) without navigating away.
  Future<void> onSessionRefresh() async {
    state = await AsyncValue.guard(() => _checkSession());
  }

  Future<void> logout() async {
    await AuthService.clearAll();
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
  }
}

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthState>(
  () => AuthNotifier(),
);

/// Derived provider — exposes the structured category list (id + name) for
/// budget creation pickers and filter sheets.
final categoriesProvider = Provider<List<CategoryInfo>>((ref) {
  return ref.watch(authProvider).when(
    data: (s) => s.categories,
    loading: () => const [],
    error: (_, __) => const [],
  );
});

/// Derived provider — exposes the DETAILED_CODE → human-readable name map
/// fetched from the backend on session validation.
final categoryNamesProvider = Provider<Map<String, String>>((ref) {
  return ref.watch(authProvider).when(
    data: (s) => s.categoryNames,
    loading: () => const {},
    error: (_, __) => const {},
  );
});
