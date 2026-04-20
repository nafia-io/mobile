# Plan: Donations Screen via Plaid-Stripe ACH

## TL;DR
Build a donations screen where users select a connected bank account, enter an amount, and donate via ACH. Backend creates a Stripe bank account token from the user's existing Plaid access token, then charges via Stripe Payment Intents. Stripe Connect (split payments to masjids) deferred to Phase 2.

## Account Setup (One-time, Manual)

1. **Stripe Account**: Sign up at dashboard.stripe.com, enable ACH Direct Debit in Settings → Payment Methods
2. **Link Plaid ↔ Stripe**: In Plaid Dashboard → Integrations, click "Connect With Stripe" to link accounts
3. **Request Payment Intents access** (PRODUCTION ONLY): Email plaid-referral@stripe.com — NOT needed for sandbox/test mode
4. **Plaid Dashboard**: Ensure `auth` product is enabled (currently only `auth` + `transactions` are used)
5. **Sandbox testing**: Plaid Sandbox works with Stripe test mode (NOT Stripe Sandbox). Use Plaid sandbox credentials + Stripe test mode keys (`sk_test_...`). No business verification needed.

## Phase 1: Backend Changes

### Step 1: Add Stripe dependency
- File: `api/build.gradle.kts`
- Add `implementation("com.stripe:stripe-java:28.2.0")` (or latest)

### Step 2: Create Stripe client wrapper
- New file: `api/src/main/kotlin/io/nafia/provider/StripeClient.kt`
- Initialize with `Stripe.apiKey` from env var `STRIPE_SECRET_KEY`
- Methods:
  - `createCustomerIfNeeded(userId: String): String` — creates/returns Stripe Customer ID
  - `attachBankAccount(customerId: String, bankAccountToken: String): String` — attaches bank account to customer, returns payment method ID
  - `createPaymentIntent(customerId: String, amount: Long, bankAccountToken: String): PaymentIntent` — creates ACH debit PaymentIntent

### Step 3: Create donation domain models
- New file: `api/src/main/kotlin/io/nafia/domain/Donation.kt`
- `Donation(id, userId, amount, currency, accountId, itemId, stripePaymentIntentId, status, createdAt)`
- `DonationRequest(amount: Long, currency: String, accountId: String, itemId: String)` — from frontend
- `DonationResponse(id, amount, currency, status)`

### Step 4: Create DonationRepository
- New file: `api/src/main/kotlin/io/nafia/repository/DonationRepository.kt`
- In-memory `ConcurrentHashMap<String, MutableList<Donation>>` keyed by userId
- `createDonation(userId, donation): Donation`
- `getDonations(userId): List<Donation>`
- `updateStatus(donationId, status): Donation?`

### Step 5: Create donation routes
- New file: `api/src/main/kotlin/io/nafia/routes/DonationRoutes.kt`
- Mount under `/api/donations`
- **`POST /donate`** — main endpoint:
  1. Receive `DonationRequest` + userId
  2. Look up user's `LinkedItem` from `UserAccountRepository` to get the `accessToken` for the given `itemId`
  3. Call Plaid `/processor/stripe/bank_account_token/create` with `accessToken` + `accountId` → get `stripe_bank_account_token`
  4. Create Stripe Customer (or reuse) via `StripeClient`
  5. Attach bank account token to customer
  6. Create PaymentIntent with `payment_method_types: ["us_bank_account"]`, amount in cents
  7. Confirm the PaymentIntent
  8. Store donation record, return `DonationResponse`
- **`GET /donations?userId={id}`** — list past donations

### Step 6: Add Plaid processor token method
- File: `api/src/main/kotlin/io/nafia/plaid/PlaidClient.kt`
- Add method `createStripeBankAccountToken(accessToken: String, accountId: String): String`
- Uses `plaidClient.processorStripeBankAccountTokenCreate(...)` from plaid-java SDK

### Step 7: Register routes and configure Stripe
- File: `api/src/main/kotlin/io/nafia/Main.kt`
- Add Stripe API key config from env var
- Register `donationRoutes()` in routing block
- Add `STRIPE_SECRET_KEY` env var (use Stripe test mode key `sk_test_...`)

## Phase 2: Frontend Changes

### Step 8: Create Donation model
- New file: `lib/models/donation.dart`
- `DonationResponse` with id, amount, currency, status

### Step 9: Add API methods
- File: `lib/services/api_service.dart`
- `createDonation(amount, currency, accountId, itemId) → DonationResponse`
- `fetchDonations() → List<DonationResponse>`

### Step 10: Create DonationProvider
- New file: `lib/providers/donation_provider.dart`
- Riverpod `ChangeNotifier` (matching existing pattern)
- State: `isLoading`, `error`, `lastDonation`
- `donate(amount, currency, accountId, itemId)` — calls API, handles loading/error
- Depends on `accountsProvider` to get list of connected accounts

### Step 11: Create DonationsScreen
- New file: `lib/screens/donations_screen.dart`
- UI:
  - Amount input field (numeric, with dollar formatting)
  - Dropdown/selector for connected bank accounts (from accountsProvider — filter to checking/savings only)
  - "Donate" button
  - Loading state during processing
  - Success/error feedback (snackbar or dialog)
  - If no accounts connected, prompt to link one first (navigate to AccountsScreen)

### Step 12: Add route
- File: `lib/router/app_router.dart`
- Add `/donate` route → `DonationsScreen`
- Could be a new bottom nav branch or a modal route from home

### Step 13: Add navigation entry point
- File: `lib/screens/home_screen.dart` (or add a FAB/button)
- Add a "Donate" button/card that navigates to `/donate`

## Phase 2+ (Deferred): Stripe Connect

When ready to split payments to masjids:
- Create Stripe Connect accounts for each masjid (Standard or Express)
- Use `transfer_data` or `application_fee_amount` on PaymentIntent to split funds
- Add masjid selection UI
- Add masjid onboarding flow (Stripe Connect onboarding)

## Relevant Files

- `api/build.gradle.kts` — add Stripe dependency
- `api/src/main/kotlin/io/nafia/Main.kt` — register new routes, Stripe config
- `api/src/main/kotlin/io/nafia/plaid/PlaidClient.kt` — add `createStripeBankAccountToken()`
- `api/src/main/kotlin/io/nafia/repository/UserAccountRepository.kt` — reuse for accessToken lookup
- `api/src/main/kotlin/io/nafia/routes/FinanceRoutes.kt` — reference pattern for new routes
- `lib/services/api_service.dart` — add donation API calls
- `lib/providers/accounts_provider.dart` — reuse for account selection
- `lib/router/app_router.dart` — add donation route
- `lib/screens/home_screen.dart` — add navigation to donate

## Verification

1. Start backend, confirm `/api/donations/donate` endpoint responds
2. In Flutter app, link a bank account via Plaid Sandbox (institution: `First Platypus Bank`, credentials: `user_good`/`pass_good`)
3. Navigate to donations screen, select the linked account, enter $5.00, tap Donate
4. Verify Stripe test mode dashboard shows a PaymentIntent for $5.00 with `us_bank_account` method
5. Verify donation appears in `GET /donations` response
6. Test error cases: no accounts linked, invalid amount, network failure

## Decisions

- **Stripe Connect deferred**: Phase 1 sends all funds to the app's own Stripe account. No masjid split.
- **No persistence**: Follows existing in-memory pattern. Donations lost on server restart.
- **No real auth**: Uses existing `user-001` hardcoded userId pattern.
- **Currency**: USD only initially. Amount in cents on backend, dollars on frontend.
- **ACH only**: No card payments. Bank account via Plaid→Stripe token flow.
- **Plaid country codes**: Current setup uses `CA` (Canada). May need to add `US` for Stripe ACH compatibility — Stripe ACH is US-only.

## Further Considerations

1. **Country code issue**: `PlaidClient.kt` currently sets `countryCodes` to `CA`. Stripe ACH is US-only. We likely need to change to `US` or add both. **Recommendation**: Add `US` to country codes for the donation flow.
2. **Plaid Link re-auth**: The Stripe bank account token is one-time use. For repeat donations from the same account, we should create a Stripe Customer + attached bank account on first donation, then reuse. **Recommendation**: Always create a Stripe Customer and attach the bank account for reuse.
3. **Navigation placement**: Should the donate button be a new bottom nav tab, a FAB on home, or a card on the home screen? **Recommendation**: Add as a prominent card/button on the home screen, not a new tab.
