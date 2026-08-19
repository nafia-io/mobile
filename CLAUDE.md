# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Verification

**Never run `flutter run`, build the app, or launch/interact with the iOS/Android simulator to test or verify changes.** Verify with `dart analyze` / `flutter analyze` and `flutter test` only. The user runs and checks the app themselves.

## Commands

```bash
# Run on device/emulator (defaults to dev.nafia.io)
flutter run

# Run on specific device
flutter run -d <device-id>

# Build against prod (nafia.io) — this is also the default with no --dart-define
flutter build apk --dart-define=ENV=prod
flutter build ios --dart-define=ENV=prod

# Build against dev (dev.nafia.io)
flutter build apk --dart-define=ENV=dev
flutter build ios --dart-define=ENV=dev

# Run/build against a local backend via ngrok tunnel
flutter run --dart-define=ENV=local

# Analyze (lint) — use dart analyze if flutter analyze crashes
flutter analyze
dart analyze lib/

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

**API layer:** `lib/services/api_service.dart` — a single static class with all HTTP calls. All methods attach a `Bearer` JWT via `_authHeaders()`. Base URL is chosen by `AppConfig.baseUrl` based on the `ENV` dart-define (`prod` → `nafia.io`, `dev` → `dev.nafia.io`, `local` → ngrok tunnel), defaulting to `prod` for release builds and `dev` otherwise — see `lib/config/app_config.dart`. Every call site appends its own `/api/...` path, so `baseUrl` must NOT include a trailing `/api`. No Dio; uses the plain `http` package.

DTOs and domain types defined **inside** `api_service.dart` (not in `models/`): `LinkedItemDto`, `TransactionsDto`, `StripeSetupSession`, `TransactionFilter`, `kTransactionPageSize`. Do not move or duplicate these without updating all import sites.

**Auth:** JWT stored in the device keychain via `flutter_secure_storage`. `AuthService` uses a two-level lookup: static `_tokenCache`/`_tokenCacheLoaded` fields serve an in-memory cache; first access reads from secure storage and populates it; `clearToken()`/`clearAll()` nils both. This avoids keychain latency on every GoRouter redirect. `AuthNotifier` (`AsyncNotifier`) validates the token on startup and exposes `categories`/`categoryNames` used app-wide for transaction filtering.

**Plaid integration:** Bank accounts are linked via Plaid Flutter SDK. After a successful link, `SyncPollerNotifier` polls `accountsProvider` every 4 seconds until `syncingItemIds` empties. On completion it calls `authProvider.onSessionRefresh()`, then runs `Future.wait([transactions, spending, budgets, goals])` in parallel, then invalidates `monthlySummaryApiProvider` and `recurringStreamsProvider`.

**Payments:** Stripe Flutter SDK for sadaqah (charitable giving) payments. Stripe publishable key lives in `AppConfig.stripePublishableKey`. The setup flow creates a SetupIntent on the backend then confirms it client-side via `Stripe.instance`.

**JSON models:** `lib/models/transaction.dart` uses `json_serializable` with a `.g.dart` generated file. `account` and `itemId` fields are enriched post-load via `Transaction.withAccount()` and are not from the API (`@JsonKey(includeFromJson: false)`). Other models implement `fromJson`/`toJson` manually. `MonthlySummary` and `CategorySpending` live in `lib/providers/monthly_summary_provider.dart`, not in `models/`.

**Islamic finance features:** The Deen tab (`deen_screen.dart`) contains giving (`giving_screen.dart`, Stripe sadaqah) and zakat calculation (`zakat_screen.dart`). These are self-contained and do not interact with Plaid data.

**Theme:** `lib/config/theme.dart` — design system with `NafiaColors`, `NafiaGradients`, and `NafiaTheme.light`. Brand palette: blue-700 (#1D4ED8), gold (#C4962A), warm cream scaffold (#F7F3EC). Font: Plus Jakarta Sans via `google_fonts`.

## Key provider patterns

Providers follow a consistent shape:
- `*State` class with `copyWith` + `initial()` factory
- `*Notifier extends Notifier<*State>` with a `fetch()` method for initial load
- Provider declared at file bottom as `NotifierProvider<..., ...>`

**Demand-driven fetches:** `accountsProvider` and `transactionsProvider` do **not** auto-fetch in `build()` — screens call `.fetch()` from `initState`. Both state classes carry `lastFetchedAt: DateTime?` and expose `isStale` (true if null or >60 s old). Always check `isStale` before calling `fetch()` in `initState` to avoid redundant calls on tab re-entry.

**Auto-fetching providers:** `spendingProvider`, `budgetsProvider`, `goalsProvider`, and `recurringStreamsProvider` fetch on first watch and are invalidated/refetched by `SyncPollerNotifier` on sync completion. `insights_provider.dart` uses `FutureProvider.family<T, DateTime>` for month-keyed data (`spendingBreakdownProvider`, `monthlySnapshotProvider`, `cashflowHistoryProvider`).

**Derived providers:** `spendingOverviewProvider` merges spending categories with budgets into sorted `SpendingBudgetItem` objects. `categoriesProvider` and `categoryNamesProvider` are derived from `authProvider`. `currentMonthlyApiSummaryProvider` returns the API value and falls back to the locally-computed `currentMonthlySummaryProvider` while loading/erroring.

## Flutter development standards

**Architecture & code quality**
- Enforce strict null safety; no `!` force-unwraps without a proven non-null guarantee
- Use `const` constructors everywhere possible to minimize widget rebuilds
- Wrap expensive subtrees in `RepaintBoundary` when they repaint independently (especially `AnimatedBuilder`/`AnimatedScale` wrappers for skeletons and press animations)
- Prefer widget composition over inheritance; extract reusable widgets early
- `insights_screen.dart` (~2200 lines) and `wallet_screen.dart` (~1700 lines) contain many private widget classes defined inline. When adding substantial new UI to these files, extract to `lib/widgets/` or a feature subfolder instead.

**State management (Riverpod)**
- Keep `Notifier` classes thin — business logic in `ApiService`, not providers
- Never call `ref.read` inside `build`; use `ref.watch` for reactive state
- Use `AsyncNotifier` for providers with async initialization (see `AuthNotifier`)
- Invalidate providers instead of duplicating state (e.g., `ref.invalidate(monthlySummaryApiProvider)`)
- Use `ValueNotifier` + `ValueListenableBuilder` to scope fine-grained local state (touch index, text cursor visibility) without rebuilding parent widgets

**Performance**
- Target 60 FPS; avoid `setState` on large widget trees — scope rebuilds to leaf nodes
- Use `ListView.builder` (never `ListView` with children) for any list that could grow
- Use `CachedNetworkImage` (`cached_network_image` package) for all network images — already applied to transaction/category icons; use it for any new `Image.network` call
- Check `isStale` before fetching in `initState` to skip redundant API calls on tab re-entry

**Platform & UI**
- Follow Material Design 3 conventions on Android; adapt spacing/typography for iOS feel
- All interactive elements must meet 48×48 dp minimum touch target
- Support both light status bar (current default) and edge-to-edge layout — don't hardcode insets; use `MediaQuery.paddingOf` or `SafeArea`
- **Always pass `useRootNavigator: true` to `showModalBottomSheet`** in any screen nested inside `ScaffoldWithNavBar` (the shell Scaffold that owns the bottom nav bar). Without it, modal sheets are pushed onto the branch navigator's overlay and the custom nav bar renders on top of them, partially or fully covering the sheet.
- **Never use a `FloatingActionButton` on the inner `InsightsScreen` Scaffold** (or any screen Scaffold nested inside `ScaffoldWithNavBar`). The outer shell's `extendBody: true` causes the FAB to render behind the nav bar or be clipped. Instead, embed interactive buttons directly in the widget tree (e.g. a `GestureDetector`-wrapped container, or an `IconButton` in a section header row).
- **Never write `SliverFillRemaining(hasScrollBody: false, child: Center(child: ...))` directly in a screen nested inside `ScaffoldWithNavBar`.** Because that shell uses `extendBody: true`, the branch screen's viewport reports the full device height including the space physically behind the nav bar, so a bare `Center` sits visually low. Use `NavAwareEmptyState` (`lib/widgets/navigation/scaffold_with_nav_bar.dart`) instead — it centers content in the space actually visible above the nav bar via `context.navBarClearance`. This applies to any empty/error state list placeholder in Wallet, Deen, Insights, etc.
- **Use `showConfirmationSheet` (`lib/widgets/confirmation_sheet.dart`) for all destructive confirmations.** Pass `destructive: true` for delete/remove actions (renders the confirm button red). Returns `Future<bool?>` — `true` means confirmed. Call it from `VoidCallback` contexts using `.then((confirmed) { if (confirmed == true) ... })`.
- **Always use skeletons instead of `CircularProgressIndicator` when loading list/card data.** Build a dedicated `*Skeleton` widget that matches the shape of the real card (same dimensions, rounded rects filled with `NafiaColors.borderLight`, animated opacity 0.35→0.75 at 900 ms repeating). See `TransactionSkeleton` in `lib/widgets/transaction_skeletons.dart` as the reference pattern. Never show a spinner for data that will render as a list or grid.
- **Skeletons on first load only — never on refresh.** When a screen already has data and the user triggers a pull-to-refresh, keep showing the existing content until new data arrives. Only show skeletons when there is no data yet (e.g. `isLoading && items.isEmpty`). In the provider's `fetch()`, preserve `transactions` and `total` during refresh — only clear them if they are empty/null. For summary cards (e.g. a total amount card), the skeleton should cover only the changing value (the amount), not the whole card frame. Implement this as an inline `AnimatedBuilder` inside the card widget, controlled by `isLoading && value == null`.
- **Deen screen body uses `ColoredBox(color: NafiaColors.scaffold)` with no rounded top corners**, matching the Insights screen pattern. Do not wrap the body in a `Container` with `BorderRadius.vertical(top: Radius.circular(28))` — that rounded treatment is reserved for the Wallet screen.
- **All `showModalBottomSheet` calls must adapt to dark mode.** Set `backgroundColor: context.nc.surface` on the `showModalBottomSheet` call itself (preferred), OR set `color: context.nc.surface` on the inner `Container`/`BoxDecoration` if using `backgroundColor: Colors.transparent`. Never use `Colors.white` or hardcoded hex colors for sheet backgrounds. Drag handles must use `color: context.nc.border`. Text fields inside sheets must use `fillColor: context.nc.muted`. See `lib/widgets/confirmation_sheet.dart` as the canonical reference.

**Testing**
- Widget tests for all custom widgets with non-trivial layout logic
- Use `flutter_test` golden tests for design-critical components
- Mock `ApiService` at the provider layer in tests, not via HTTP interception

## Dev environment note

`AppConfig` picks its base URL from the `ENV` dart-define (`prod`, `dev`, or `local`; see `lib/config/app_config.dart`). `dev` (the default for `flutter run`) points at the stable `https://dev.nafia.io/api` server. `local` points at `AppConfig._localUrl`, an ngrok tunnel for testing against a backend running on your own machine — update that constant when the tunnel URL changes.

`AppConfig.disableCategoriesCache` must be `false` in production. It is set to `true` during active development to force fresh category fetches; leaving it `true` in a release build causes 2 extra API calls on every session start.
