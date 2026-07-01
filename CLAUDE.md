# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# Run on device/emulator
flutter run

# Run on specific device
flutter run -d <device-id>

# Build
flutter build apk
flutter build ios

# Analyze (lint)
flutter analyze

# Run tests
flutter test

# Run a single test file
flutter test test/widget_test.dart

# Regenerate JSON serialization code (after modifying @JsonSerializable models)
flutter pub run build_runner build --delete-conflicting-outputs
```

## Architecture

**State management:** Riverpod (`flutter_riverpod`). Every domain area has a `*Notifier` (extends `Notifier<State>`) with a corresponding `*Provider` defined at the bottom of the provider file. Async session check uses `AsyncNotifier`.

**Navigation:** `go_router` with a `StatefulShellRoute` for the bottom nav bar. The shell has 5 branches: Home, Wallet, Insights, Deen, Profile. Routes outside the shell (Accounts, Donate, Goals, Settings as full-screen) use `parentNavigatorKey: _rootNavigatorKey`. Auth redirect is handled in `GoRouter.redirect` — checks `AuthService.getToken()` on every navigation.

**API layer:** `lib/services/api_service.dart` — a single static class with all HTTP calls. All methods attach a `Bearer` JWT via `_authHeaders()`. Base URL switches between prod (`nafia.io/api`) and a dev ngrok tunnel based on `kReleaseMode` — see `lib/config/app_config.dart`. No Dio; uses the plain `http` package.

**Auth:** JWT stored in the device keychain via `flutter_secure_storage`. `AuthService` handles token + category cache persistence. `AuthNotifier` (Riverpod) validates the token on startup and exposes `categories`/`categoryNames` used app-wide for transaction filtering.

**Plaid integration:** Bank accounts are linked via Plaid Flutter SDK. After a successful link, `SyncPollerNotifier` polls `accountsProvider` every 4 seconds until `syncingItemIds` empties, then cascades a full refresh of all derived providers (transactions, spending, budgets, goals, monthly summary).

**Payments:** Stripe Flutter SDK for sadaqah (charitable giving) payments. Stripe publishable key lives in `AppConfig.stripePublishableKey`. The setup flow creates a SetupIntent on the backend then confirms it client-side via `Stripe.instance`.

**JSON models:** `lib/models/transaction.dart` uses `json_serializable` with a `.g.dart` generated file. Other models implement `fromJson`/`toJson` manually.

**Theme:** `lib/config/theme.dart` — design system with `NafiaColors`, `NafiaGradients`, and `NafiaTheme.light`. Brand palette: blue-700 (#1D4ED8), gold (#C4962A), warm cream scaffold (#F7F3EC). Font: Plus Jakarta Sans via `google_fonts`.

## Key provider patterns

Providers follow a consistent shape:
- `*State` class with `copyWith` + `initial()` factory
- `*Notifier extends Notifier<*State>` with a `fetch()` method for initial load
- Provider declared at file bottom as `NotifierProvider<..., ...>`

The `categoriesProvider` and `categoryNamesProvider` are derived from `authProvider` and used across filter sheets to avoid redundant API calls.

## Flutter development standards

**Architecture & code quality**
- Enforce strict null safety; no `!` force-unwraps without a proven non-null guarantee
- Use `const` constructors everywhere possible to minimize widget rebuilds
- Wrap expensive subtrees in `RepaintBoundary` when they repaint independently
- Prefer widget composition over inheritance; extract reusable widgets early

**State management (Riverpod)**
- Keep `Notifier` classes thin — business logic in `ApiService`, not providers
- Never call `ref.read` inside `build`; use `ref.watch` for reactive state
- Use `AsyncNotifier` for providers with async initialization (see `AuthNotifier`)
- Invalidate providers instead of duplicating state (e.g., `ref.invalidate(monthlySummaryApiProvider)`)

**Performance**
- Target 60 FPS; avoid `setState` on large widget trees — scope rebuilds to leaf nodes
- Use `ListView.builder` (never `ListView` with children) for any list that could grow
- Cache network images; avoid rebuilding image-heavy widgets on parent state changes

**Platform & UI**
- Follow Material Design 3 conventions on Android; adapt spacing/typography for iOS feel
- All interactive elements must meet 48×48 dp minimum touch target
- Support both light status bar (current default) and edge-to-edge layout — don't hardcode insets; use `MediaQuery.paddingOf` or `SafeArea`
- **Always pass `useRootNavigator: true` to `showModalBottomSheet`** in any screen nested inside `ScaffoldWithNavBar` (the shell Scaffold that owns the bottom nav bar). Without it, modal sheets are pushed onto the branch navigator's overlay and the custom nav bar renders on top of them, partially or fully covering the sheet.
- **Never use a `FloatingActionButton` on the inner `InsightsScreen` Scaffold** (or any screen Scaffold nested inside `ScaffoldWithNavBar`). The outer shell's `extendBody: true` causes the FAB to render behind the nav bar or be clipped. Instead, embed interactive buttons directly in the widget tree (e.g. a `GestureDetector`-wrapped container, or an `IconButton` in a section header row).

**Testing**
- Widget tests for all custom widgets with non-trivial layout logic
- Use `flutter_test` golden tests for design-critical components
- Mock `ApiService` at the provider layer in tests, not via HTTP interception

## Dev environment note

`AppConfig._devUrl` points to an ngrok tunnel URL that changes. Update `lib/config/app_config.dart` when the tunnel URL changes. `AppConfig.disableCategoriesCache = true` during active development to avoid stale category data.
