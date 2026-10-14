# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Long-form design notes live in `docs/design-notes/`, one file per area. The index under "Design notes" below lists every note by title. Read the file for the area you are changing before editing it.

## Verification

**Never run `flutter run`, build the app, or launch/interact with the iOS/Android simulator to test or verify changes.** Verify with `dart analyze` / `flutter analyze` and `flutter test` only. The user runs and checks the app themselves.

**Exception: the user's long-lived dev simulator.** The user keeps the iPhone simulator booted and `flutter run` going in their own terminal (started with `mobile/scripts/dev-run.sh`), and the backend runs externally. When the user asks you to look at, test, or reproduce something in the app, you may attach to that already-running simulator:

- First call the iOS Simulator `control` tool with `action: "attach"` on the booted device (no `device` arg), then `screenshot` / `tap` / `swipe` / `text` to drive it.
- Never start, stop, restart or boot `flutter run`, the simulator, or the API/MySQL. Never run `nafia-verify` (`up`/`app`/`down`) or `xcrun simctl shutdown/erase/uninstall`. Never `flutter build` or `flutter install`.
- You do not hot reload or restart. After editing code, tell the user to press `r` (reload) or `R` (restart) in their terminal, then continue once they confirm.
- If no simulator is booted or the app isn't on screen, say so and ask the user to start it; do not start it yourself.
- The simulator drive tools are the only sanctioned way in; do not build or launch anything else. Analyze/test rules above still apply to everything else.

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

### Design notes (moved to `docs/design-notes/`)

Read the file for the area you are changing. Each line is one note; the full text is in the linked file.

**accounts and sync** ([accounts-and-sync.md](docs/design-notes/accounts-and-sync.md))

- Deep links
- Config sync
- Plaid integration
- The breakdown sheet is three bands, not a list with a grey tail.
- The pending glyph is the only status glyph, because Plaid doesn't give the app another one to show.
- Deleting the account is a full-screen, two-page flow, not a dialog — `DeleteAccountScreen` (`screens/delete_account_screen.dart`, route `/settings/delete-acc...

**auth and onboarding** ([auth-and-onboarding.md](docs/design-notes/auth-and-onboarding.md))

- Auth
- The client sends the version it holds; the server decides.
- `NotificationsNotifier.warmUp()` is fired **unawaited** from the splash the moment the session resolves, and again from the deck's own `initState` — a second...
- Onboarding tour and sign-in share one visual system — the gold mihrab arch.
- The tour and the gated steps never share a swipe, and the tour never reuses the login screen.
- `LoginScreen` is where credentials live
- The provider buttons are the providers' own, from packages — we do not draw them
- Email sign-up is two steps in the one sheet: the form (which opens the account, unconfirmed), then the emailed code (`EmailCodeStep`, `widgets/onboarding/ema...
- A relaunch resumes onboarding where it was left
- The paywall / free-trial prompt (`PaywallSlide`) is a picture with meaning, drawn into the backdrop — and it never scrolls.
- Subscribing plays one continuous shot from the paywall into connect-a-bank ("its root firm") — `SubscribeTransition` (`widgets/onboarding/subscribe_transitio...
- The user's name is asked for once, on Profile — never at sign-up.

**currency and time** ([currency-and-time.md](docs/design-notes/currency-and-time.md))

- Scrollable bottom sheets follow `currency_change_sheet.dart`'s shape, spacing included.

**email and notifications** ([email-and-notifications.md](docs/design-notes/email-and-notifications.md))

- Tinted surface + accent, never a saturated slab.
- Tapping the push marks its own notification card read, not dismissed, before navigating.

**giving** ([giving.md](docs/design-notes/giving.md))

- Round Ups: no placeholder, setup is one question per screen (Figma "Round Ups redesign").
- Turned off is kept, and a declined charge can be retried.
- What scrolls and what is pinned is a content decision.
- A stalled charge is named on the breakdown, and an unsettled total is withheld.
- Round Ups overview
- Round-up charge date
- Round-ups / currency
- Donations
- Masjids have a logo and a banner; funds have neither.
- Every money figure on the review comes from `POST /api/sadaqah/quote` (`SadaqahApi.quoteDonation` → `models/donation_quote.dart`), fetched when the step is r...
- Sadaqah is a type, not a switch.
- The sadaqah glyph is `Icons.volunteer_activism_outlined` in `NafiaColors.gold`
- Charity images and the Sadaqah feed.

**goals and amanah** ([goals-and-amanah.md](docs/design-notes/goals-and-amanah.md))

- `Goal` distinguishes three states that were previously one getter, and conflating them again mis-renders both: **`isReached`** is derived (`confirmedAmount >...
- The Goals list leads with this month, not with a cash-flow hero.
- `GoalSpendSheet` (`widgets/goals/goal_spend_sheet.dart`, its own file — `goals_widgets.dart` is already ~1200 lines) records money paid toward a goal from ou...
- Every amount of money the user types goes through `AmountInput` (`widgets/amount_input.dart`)
- Creating a goal is a full-screen flow of one question per screen, not a sheet (`/goals/new`).
- Amanah is native-row/converted-total like everything else.
- Goal contributions are one feed, and a switch moves between it and the months.

**home and navigation** ([home-and-navigation.md](docs/design-notes/home-and-navigation.md))

- Navigation
- Delete lives in the AppBar, not the form.
- The Accounts tab (Wallet › Accounts) is one hero card, a composition card, two small reads and four groups — Figma file `VMII7deW9m6aFYrvd2We5E`, page "Accou...
- Every pushed page uses the brand banner.

**insights and reports** ([insights-and-reports.md](docs/design-notes/insights-and-reports.md))

- Reporting-currency conversion
- Insights renders in the reporting currency.
- Changing the reporting currency
- `Goal.currency` and `BudgetWithSpending.currency` are the currency the _target/limit_ is stamped in — normally the reporting currency (a change rewrites both...
- Reporting-currency approximation
- `_ApproxReportingAmount` sits **beside** the hero amount in the same baseline-aligned `Row` (`crossAxisAlignment: CrossAxisAlignment.baseline`), not on a lin...
- `InsightsTagScope` / `InsightsQuery` (`models/insights_query.dart`) are the Riverpod family keys.
- Reports → Income / Spending (`BreakdownTab`) is one widget over a flow, and the pie and its Summary are one interaction.
- A tap selects a slice, it stays selected, and a tap on anything else clears it.
- The pie has a legend, kept to one line.
- The pie's skeleton is the pie's own geometry, and a month with no data is one centred placeholder.
- `ReportSummarySection` (`GET /reports/summary`, keyed by `reportSummaryProvider((query, bucketId))`) shows total (+ the slice's share), transaction count, th...
- A selected category slice opens into its subcategories — in the pie and in a list directly under the chart, above the Summary — from one fetch.
- The pie opens the slice by swapping its one section for the pieces — in the same pie.
- Every radius is driven by `DonutChart`'s own animations, and fl_chart's tween is off (`duration: Duration.zero`).
- Two levels of selection, and touches are resolved by `DonutChart._hitTest`, not fl_chart.
- `ReportBreakdownChart._split()` draws nothing when there is nothing honest to draw: no selection, pieces still loading, **fewer than two** (one piece is the...
- A selected slice (or piece) lists the transactions it counts, under the Summary.
- The fullscreen Cash Flow Sankey draws the server's graph as it is: income categories → one hub → expenses, sadaqah and savings.

**misc** ([misc.md](docs/design-notes/misc.md))

- `NEXT CHARGE` shows the **amount** beside the date (`nextChargeTotalCents` / `nextChargeLabel`), and that is a genuinely different number from the accumulate...
- Condition rows animate in/out.

**platform and infra** ([platform-and-infra.md](docs/design-notes/platform-and-infra.md))

- The icon set rides the existing config-version mechanism

**recurring and bills** ([recurring-and-bills.md](docs/design-notes/recurring-and-bills.md))

- Recurring screen (`/recurring`) is Upcoming / All, with a detail page at `/recurring/:streamId`.

**review queue** ([review-queue.md](docs/design-notes/review-queue.md))

- The gap a departed card leaves closes on an `AnimatedSize`.
- The card is never left where the thumb let go.
- Testing the deck has three traps, all of which silently pass the wrong path.
- The notifications screen is a log, not a second deck.
- The badge counts unread, and unread is not "not dismissed".
- Unread dots are snapshotted, not read live.
- Only two states, ever — but the tap-and-hold in the Wallet list is a toggle, either direction.
- `PressAndHold` regression: a hold released the instant it commits must not freeze the wash.
- List rows.
- `reviewQueueProvider`
- The deck
- "Acknowledge all" is the header's other icon button

**subscription** ([subscription.md](docs/design-notes/subscription.md))

- The Nafia subscription is sold through the stores
- The legend has a search that exists only when the strip overflows.
- The subscription (Hilal) screen never scrolls and is never still.

**tax receipts and donors** ([tax-receipts-and-donors.md](docs/design-notes/tax-receipts-and-donors.md))

- `CategoryIconCache` (`services/category_icon_cache.dart`, shared via `categoryIconCacheProvider` so tests hand a widget a fake) fetches an SVG the first time...
- Details that are easy to break: the **first reading of a session is adopted as the baseline, not a change** (otherwise every cold start refreshes everything)...
- A real stack of paper, drag-driven.
- A dismissal leaves upward, where a throw never goes.
- Location is offered, never assumed.
- The amount's own screen position never moves, whether or not there's an approximation to show beside it — enforced structurally, not just by leaving it uncon...
- Labels are chosen, not shoved.
- The zoom is one picture that moves, not two that fade.
- A second regression, same root symptom (the red Riverpod crash), different cause entirely: `_markSeenOnOpen` mutating `rootContainer` synchronously from `ini...
- Tax receipts and donor details.
- The Tax receipts screen filters by year with a pill, not chips.

**transactions and categories** ([transactions-and-categories.md](docs/design-notes/transactions-and-categories.md))

- Category icons: fetched per use, kept indefinitely, dropped only when `revisions.icons` moves.
- A glyph never holds its row up.
- Subcategories — and tags — share the `categories` namespace
- Custom categories
- The row follows `WalletTransactionCard`'s elevated-card recipe, not a flat list row
- A page failing is not the screen failing.
- Category and subcategory are two independent choices (Figma file `VMII7deW9m6aFYrvd2We5E`, page "Categorize & Budgets redesign", section "Category & subcateg...
- Budgets can be set on a subcategory.
- Rules
- Rules combine per-action, not per-rule — and the Rules list says so.
- The rule editor's "Goal" action counts matching expenses as money spent toward one of the user's goals
- `ruleSummary(condition, {labelFor})` reads as one natural-language sentence, not a list of `and`-joined fragments.
- The rule editor's "Type" row is one choice, not two switches.
- The editor's "Then" section is one grouped card of three rows, not three floating boxes.
- No match-count stats anywhere in the rules UI, by design.
- Rules list reorder
- `RulesNotifier.reorder` is optimistic and collapses a burst.
- The failure rollback _slides_, it doesn't snap.
- The detail sheet no longer shows a page-level skeleton, and shouldn't again.
- Still a bottom sheet, not a dedicated screen — a deliberate call, not an oversight.
- The status pill (`_StatusBadge`) floats top-right via `Positioned` instead of sitting in the flow below the amount.
- The sheet's layout is: hero → one meta strip → a card of category, tags and type → a card of goal and note.
- Shared transaction edits: one channel, every copy.
- There is no exclusion switch any more — ignoring a transaction is choosing "Ignored" in the Type row.
- An ignored transaction says so, in place.
- `tagsProvider` (`providers/tags_provider.dart`) is a **read-through facade over the `categories` config namespace** — a deliberate reversal of its original d...
- `CategoriesNotifier` is the single writer of that ConfigStore entry, and `TagsNotifier` deliberately owns no write of its own.
- `showTagPickerSheet` (`widgets/tags/tag_picker_sheet.dart`) saves live — a deliberate reversal of its original commit-on-Done shape.
- The transaction detail sheet's `_TagsRow` no longer fetches on open.
- A tag edit patches every copy locally — no full refetch.
- On a transaction _list_ row, tags are `TagDots` (`widgets/tags/tag_dots.dart`), not chips
- `TagDots` takes **ids plus the tag list**, and resolving them is the entire point — `Transaction.tagIds` is authoritative about _which_ tags a row carries, w...
- Tags, the pending glyph, the note glyph and the sadaqah glyph on `WalletTransactionCard` are all opt-in, off by default, and the Wallet transactions tab is t...
- The note glyph is gated on `tx.hasNote`, never on `tx.notes` being non-blank — the list response no longer carries the note text at all, only whether one exi...
- Tag scope: ANY on Reports, where the Wallet list is ALL.
- Settings → Tags
- STATUS is the same three-option segmented control as TRANSACTION TYPE, and factored into one `_segmentedRow` helper once the second section needed the identi...
- Display by (Category / Merchant) is not in the control row — it is `ReportGroupByToggle` (`widgets/reports/report_group_by_toggle.dart`), an icon-only vertic...
- The split opens briefly and at once.
- `ReportSubcategorySection` sits between the legend and the Summary — what a slice is made of comes before the figures about it — and **appears and goes at on...
- State is `ReportTransactionsNotifier` (`providers/reports_provider.dart`), the recurring-detail list's shape: an edit made to one of its rows anywhere else (...
- Colour is the painter's job, so the inline preview and the fullscreen view can't drift apart
- Tapping a category in the fullscreen Sankey zooms onto it and shows how its subcategories flow in or out.
- `buildSankeyFocusFlow` makes the focus graph: the pool → the category → its subcategories for an expense, subcategories → category → pool for an income — the...
- A tap anywhere on a category counts, and hit-testing is exact.
- A bar's label is on the side that faces the middle of the canvas — by position, not column
- Transaction kinds: normal, transfer, refund, ignored.
- `showTransactionKindSheet` (`widgets/transaction_kind_sheet.dart`) asks "What is this?" as a short **multi-step flow with nothing to save**.
- `applyTransactionKind(context, transaction, choice)` (in `transaction_detail_sheet.dart`) is the single save path: `PUT .../kind`, whose answer is the row **...
- Split: a purchase paid in full but owed in part (`TransactionKind.split`, and `splitPayment` for the credits that paid it back).
- "Transaction review" in Settings → Notifications is a push preference, nothing more — review itself is always on.
- This is genuinely hard to catch with a naive widget test, and `transaction_detail_sheet_test.dart` documents exactly why: Riverpod's probe for this (`debugCa...
- Detail sheet — no manual switch.
- Every row's post-write patch goes through `rootContainer`, never `ref` — this is what makes "closed before the request lands" and "reopened while it's still...
- Finishing the queue during a visit — by swiping the last card or by acknowledging all — closes the screen on its own, with no button to tap.
- Each card is `ReviewCardContent` (`widgets/review/review_card_content.dart`), a purpose-built layout — deliberately *not* the transaction detail sheet's own...
- The whole card is the tap target for the full sheet — there is no separate "More details" link any more.
- A change made in the sheet opened from a card shows up on that same card — through the channel, with nothing wired between them.
- A transaction's displayed category name must be resolved live, never read off the transaction itself.


**API layer:** `lib/services/api_service.dart` — a single static class with all HTTP calls. All methods attach a `Bearer` JWT via `_authHeaders()`. Base URL is chosen by `AppConfig.baseUrl` based on the `ENV` dart-define (`prod` → `nafia.io`, `dev` → `dev.nafia.io`, `local` → ngrok tunnel), defaulting to `prod` for release builds and `dev` otherwise — see `lib/config/app_config.dart`. Every call site appends its own `/api/...` path, so `baseUrl` must NOT include a trailing `/api`. No Dio; uses the plain `http` package.

DTOs and domain types defined **inside** `api_service.dart` (not in `models/`): `LinkedItemDto`, `TransactionsDto`, `StripeSetupSession`, `TransactionFilter`, `kTransactionPageSize`. Do not move or duplicate these without updating all import sites.

The server-side version is **not** a plain edit counter — it composes the shipped taxonomy version with the user's own counter, so pushing a new default taxonomy invalidates every device including users who have never customised anything. Treat it as **opaque** and compare only for equality; nothing about its value is meaningful to the client.

A fetched file is also tagged with the version it belongs to (`x-amz-meta-icon-set-version`, written onto the object by the assets repo's sync). If that differs from the version held — the server was deployed since the splash check — the cache invalidates itself and adopts the new one, so a mid-session icon change heals without waiting for the next launch; the very first icon on a device just records its version (no reload storm), and a response without the tag is trusted as the version already held. An invalidation while a request is in the air bumps an epoch so the old set's answer is discarded and asked for again, never written into the new one.

**Alcohol and Gambling carry a diagonal slash** (`haram()` in the generator: the glyph is clipped away either side of the slash so it reads as a cut through it) — marking them haram in the Islamic-finance sense, named plainly. Bars & pubs is a plain tumbler and is not slashed.

The notifier reads `GET /finances/sync-status` — `{state: SYNCING|IDLE|FAILED, revision}` — and keeps the two things it carries apart. **`state` answers "is more data on its way?"** and drives the Home indicator and whether to keep looking; server-side it covers the bank still importing, not just our queue (see `api/CLAUDE.md`, *Sync progress*). **`revision` answers "has data changed since I last looked?"** and drives the refresh: it is **opaque** (compare for equality, never order it) and moves once per finished sync run, after that run's totals are consistent. So the app refreshes after the first wave of a new link (this month appears), again after the history, and for a webhook-driven sync nobody was watching — exactly when there is something new, and no more often. `refreshAfterSync` (`providers/data_refresh.dart`) is what runs: the ordinary `refreshAfterDataChange` cascade plus what only a sync moves (accounts, net-worth chart/breakdown, sadaqah, goal history, round-ups, the notification feed).

**Payments:** Stripe Flutter SDK for sadaqah (charitable giving) payments. Stripe publishable key lives in `AppConfig.stripePublishableKey`. The setup flow creates a SetupIntent on the backend then confirms it client-side via `Stripe.instance`.

**JSON models:** `lib/models/transaction.dart` uses `json_serializable` with a `.g.dart` generated file. `account` and `itemId` fields are enriched post-load via `Transaction.withAccount()` and are not from the API (`@JsonKey(includeFromJson: false)`). Other models implement `fromJson`/`toJson` manually. `MonthlySummary` and `CategorySpending` live in `lib/providers/monthly_summary_provider.dart`, not in `models/`.

**Islamic finance features:** The Deen tab (`deen_screen.dart`) contains giving (`giving_screen.dart`, Stripe sadaqah) and zakat calculation (`zakat_screen.dart`). These are self-contained and do not interact with Plaid data.

**Goals:** `GoalsScreen` → `GoalDetailScreen` (`screens/`), with `showGoalOptionsSheet` (`widgets/goals/goals_widgets.dart`) as the detail screen's "..." menu — a bottom sheet, never a `PopupMenuButton`, and `isScrollControlled` + internally scrolling because four rows no longer fit the default 9/16-of-screen cap on a short device.

The `AmanaSubTabBody` **OUTSTANDING** list is an `AnimatedSliverList<AmanahRecord>` keyed by `record.id` (see the Platform & UI list-animation bullet), so a debt/loan slides in when it's created, and collapses out when it's deleted or settled — a `contribute` just rebuilds the row in place (same id). The record's "..." sheet (`_showAmanahActions`) is built from `_AmanahMenuRow`s mirroring `showGoalOptionsSheet`; a **settled** record's sheet offers **Unmark as Complete** (`AmanahNotifier.markUnpaid` → `AmanahApi.markAmanahUnpaid` → `POST /api/amanah/{id}/mark-unpaid`, the inverse of `mark-paid`), which drops it from the settled sheet and animates it back into the outstanding list. `markUnpaid` leaves `paidAmount` untouched server-side, so any partial contributions survive the reopen.

**Round-ups is scoped to the month.** `ACCUMULATED` is now labelled **`This month`**, because that is what it is: the server windows the accrual to the first of the _caller's_ month (`RoundUpsOverview.accrualPeriodStart`), so the figure resets at the user's own month boundary instead of describing however many months had gone uncharged. `Qualifying Purchases` carries a `since Sep 1` subtitle for the same reason — a list that silently resets reads as purchases having gone missing.

**Home notifications are server-owned.** `HomeNotificationStack` (`widgets/home/home_notification_stack.dart`) replaced `UpcomingSadaqahBanner`, which decided for itself when to speak by comparing the round-ups charge date against a hardcoded three-day window — product copy and timing living in a shipped binary, able to express only what one endpoint happened to return. Everything on the deck now comes from `GET /notifications/feed` (`AppNotification`, `providers/notifications_provider.dart`); the app renders, it does not decide.

It is now a pile. Cards behind are scaled down, pushed down and fanned a degree or two about a pivot **below** the deck (`_pivot`, `Alignment(0, 2.4)`) the way hand-squared paper actually sits; the alternating sign in `_depthTilt` is what stops it reading as a machined fan. A horizontal drag lifts the top card off that pivot so it swings and rotates under the thumb, and **every card behind rises on the same `progress` value** — `_depthScale`, `_depthY` and `_depthTilt` are tables indexed by a _continuous_ depth (`slot - progress`), interpolated, never stepped. That single shared number is what makes the pile move as one object instead of as a set of independently animating widgets, and it is also what makes the swap invisible: by the time a throw completes, the second card is already at the front card's exact resting transform, so advancing `_top` and zeroing `_drag` in the same frame has no cut to see. Past `_commitFraction` of the width (or `_commitVelocity`) the card is thrown clear and lands at the back; short of it, it springs back on `easeOutBack`. The only seam interpolation can't hide is the thrown card reappearing at the bottom of the pile, which is what `_land` fades in.

**No counter and no dots.** The depth of the pile _is_ the count. A stack that has to be captioned "1/3" is not reading as a stack. `_maxDepth` caps it at two cards behind — past three layers a pile reads as clutter, not as "a few more".

**A throw cycles; it never dismisses.** Dismissal is the × alone. The two are deliberately different gestures because they have very different consequences: moving through the pile is free and reversible, dismissing is permanent and server-side, and a swipe-to-dismiss deck would make the cheap gesture do the expensive thing (a user flicking through three cards would silently destroy two). Either direction advances — taking the top sheet off a pile works whichever way you pull it.

Every card on the pile is in the tree with its own ×, so all but the front are wrapped in `IgnorePointer`. Behind them sits an invisible sizer — every card again, at `Opacity(0)` inside `IgnorePointer`/`ExcludeSemantics` and with `measuring: true` so it builds no `InkWell` and no close button. It exists because cards in a pile must be **the same size**: the deck is as tall as its tallest member, and a height that changed mid-drag would jolt everything below it while the thumb was still down. Cards are stretched to that shared height, which is why the card's Row is `CrossAxisAlignment.center` — top-aligned, a short card's slack all pools under the text and reads as mis-padding.

The `_Deck` Column is `mainAxisSize.min`, and it is load-bearing rather than cosmetic: `AnimatedBanner` reveals the deck through a `SizeTransition`, whose `Align` hands the child loose constraints all the way down the screen, and a bare `Stack` takes **every pixel** of them (a real regression — the deck rendered 560px tall the moment that Column was dropped).

**Both settles go through `_settleTo`, and the `reset()` in it is load-bearing.** `_throw` is a bare 0..1 `AnimationController`, and `animateTo(1)` on one **already sitting at 1 completes in the same frame** — so the first settle of a session played and every one after it snapped the card instantly to its destination. `pumpAndSettle` cannot see this (the end state is identical either way), which is why `home_notification_stack_test.dart` drags **twice** and asserts on the _mid-flight_ position of the second.

`NotificationHistoryNotifier` is a **separate notifier**, not another field on `NotificationsNotifier`, because the two are opposite reads: that one is the live deck, held all session and swept by a timer that _drops_ expired rows from state; this one is a growing log that must **keep** them. Folding them would put a paginated list behind the provider the deck watches (rebuilding the deck on every page load) and point that expiry sweep at data it must not touch. `logout()` invalidates both.

`relativeTimestampLabel` (`utils/calendar_date.dart`) is the row's "when": Just now → `12m ago` → `3h ago` → `relativeDayLabel`'s Today/Yesterday → `MMM d`, with the year added past the year boundary since "Mar 3" alone reads as this March. Hours stop at the **calendar day**, not at 24 of them — "18h ago" is a worse answer than "Yesterday" once the date has changed.


**On Save, `showApplyRuleScopeSheet` (`widgets/rules/apply_rule_scope_sheet.dart`) asks "Apply this rule to…"** with two buttons — primary **"Upcoming only"** (`RuleApplyScope.upcomingOnly`), secondary **"All transactions"** (`allHistory`). Dismissing returns `null`, which **abandons the save** (same rule as the currency-change / subcategory / tag-picker sheets). The choice flows through `rulesProvider.create`/`update`'s `reapplyAll` → `ApiService`'s `reapply: UPCOMING_ONLY | ALL_HISTORY`. "All transactions" runs async server-side; the editor pops after raising a `showTopToast` ("Applying to past transactions — this may take a moment."). The sheet is skipped on a **pure rename** of an existing rule (`_conditionChanged`/`_actionsChanged` both false). Save failures now use `showTopToast`, not a `SnackBar`.

`Transaction.merchantName`/`.description` (nullable, populated going forward only — same caveat as above) are shown in the detail sheet: `merchantName ?? title` renders as the big header, and `description` renders as a smaller muted line beneath it only when `shouldShowDescription()` (`utils/transaction_display.dart`) says it adds information beyond the merchant (case-insensitive, trimmed compare) — most transactions have no separate description worth showing, so the common case stays a single line. Each of those two lines is a `CopyableLine` (`widgets/copyable_line.dart`).

The one field that genuinely doesn't exist until that background fetch resolves — the reporting-currency line — has its own zero-layout-shift treatment rather than a skeleton: it reserves a flat 4px when there's nothing to show (`approxReportingAmountLabel` returns null) and fades in via `_FadeInOnce` when it appears, so its arrival never nudges anything below it and never needs a shimmer placeholder for something that's genuinely optional. A per-row shimmer was considered and rejected for this one field specifically — it's bonus information, and a skeleton bar under the hero amount would draw more attention to it than a secondary approximation deserves.


**The sheet is bounded by the safe area and scrolls inside.** `showModalBottomSheet(useSafeArea: true)` keeps its top edge below the status bar/notch, and its body is a `Flexible` scroll view, so a sheet taller than the screen — small phone, large text, a long list of refunds — scrolls instead of running under the status bar. There are deliberately **no custom swipe gestures** (swipe-up-to-expand / swipe-down-to-collapse were built and removed at the user's request): the sheet dismisses with the route's standard drag.

The header can only summarise state it can see, and each row owns its own optimistic state, so the sheet passes every row an `onEdit` (`TxEdit`) that says a **successful** edit on the shared channel (see **Shared transaction edits** below); the sheet, listening to that channel for its own transaction, folds it into `_TransactionDetailSheetState._tx`. The rows' `_editedLocally` guard is what stops that rebuild from echoing back into them. A failed edit reverts the row and never reaches `onEdit`, so the header never claims a change that didn't happen.

- **Edits must be idempotent** ("set it to this", never "toggle" or "add one"): the surface that made the edit hears its own edit back. That is why a row's `onEdit` is enough — hosts publish it, they do not also patch their own copy, and nothing else needs telling.
- **It is a synchronous broadcast on purpose**, so two edits made back to back reach every holder in the order they were made; a state-notifier's coalesced notifications would not promise that.
- **Adding a surface is two lines, and nothing else needs to change**: publish what it edits, listen for what it holds. The Wallet list, the deck, the category list and the sheet did exactly that; the per-field `onTransactionTagsChanged`/`NoteChanged`/`SadaqahChanged`/`KindChanged` methods on `TransactionsNotifier`, the sheet's `onChanged` callback and the review card's private copy were all deleted for it.
- **`transactionEditsFor(context)`** publishes on the mounted scope's channel and falls back to `rootContainer` once the context is gone — a save that lands after its sheet closed is still heard (the same container in a running app; tests with a plain `ProviderScope` get their own).
- **What it does not carry**: *seen* (it moves cards in and out of the deck and keeps its own rules — `ReviewQueueNotifier.setSeen`), and *list membership*. The Wallet list still drops a row whose edit leaves it outside an active tag filter, and a category's list still reloads with `refresh()` when a row leaves the category; that is each list's own business.
- **Not routed through it**: sadaqah's Deen tab (`sadaqahProvider` holds `SadaqahItem`s, not transactions). `applyTransactionKind` tells it directly (`onTransactionSadaqahChanged`) when a row moves into or out of the Sadaqah type, as the old switch did.
- `test/providers/transaction_edits_test.dart` pins the fan-out (list, deck cards, swiped cards, category list, ordering, "unknown id is ignored", "each copy keeps its own shape") and `transaction_detail_sheet_test.dart` pins the open sheet hearing an edit from elsewhere.

**Tags:** `Tag` (`models/tag.dart`) is the app's second labelling axis and is deliberately **off the money path** — nothing in budgets, goals or round-ups reads one, and the one place insights does (the Reports tag scope, below) only _narrows_ a total rather than contributing to one. That is why a transaction carries many tags but exactly one `Category`: there is no amount to divide between them. Do not reach for a tag to express something that should change a total.

Tags share the `categories` namespace rather than getting one of their own for the same reason subcategories do, and here the server settles it: tags live in the same `user_category_config` document and every tag mutation bumps the same `categories` counter, so a second namespace would be a second version that can only drift. `CategoriesState.tags` / `cachedTagsProvider` expose them, and `CategoryConfigPayload` **inlines** them on `/auth/me` and every sign-in — so tags cost the splash **zero extra round trips**, which is the only reason it is acceptable for a startup-path screen to depend on them.

It caps at `kMaxTagsPerTransaction` (**5**, mirroring the backend). Hitting the cap used to be a jarring instant — a static text hint popping in and pushing the list down, every unselected row snapping to 40% opacity in the same frame, and a still-visible "Create" button that quietly did nothing once at the limit (its `onPressed` was disabled, but nothing said why). There is now **no standing hint at all** — explaining the limit statically was redundant with the feedback a tap already gives, and doubling up just meant two things saying the same thing at different volumes. Instead: every row's dim is an `AnimatedOpacity` rather than a snap, and — the actual fix for "why didn't my tap do anything" — a disabled-looking row still responds to a tap: it fires a haptic and `showTopToast`'s "Remove a tag to add another." instead of going inert. The "Create" prompt (still an `AnimatedSwitcher`-wrapped slot that cross-fades in/out as a query starts/stops being creatable, rather than inserting a widget and pushing the list) follows the identical rule — it stays visible and tappable at the cap, and tapping it gives the same toast rather than silently no-op'ing or vanishing. An already-selected row stays fully tappable at the cap so it can be removed, and the header always shows `n/5`.

**Height is a cap, not a fixed size.** `ConstrainedBox(maxHeight: 0.7 * screen)` wrapping a `Column(mainAxisSize: MainAxisSize.min)` with `Flexible(ListView(shrinkWrap: true))` for the rows — not the fixed `SizedBox(height: 0.7 * screen)` this used to be, which reserved 70% of the screen even for a two-tag list. This is the same shrink-to-fit-then-cap shape `currency_change_sheet.dart` establishes (see the Scrollable bottom sheets note above): short content sizes to itself, long content caps and scrolls, and a `ListView.builder` under `shrinkWrap: true` stays lazy either way.

Dots are ordered by the **config list**, not by the order the ids arrived, so a row's dots don't reshuffle between two fetches of the same data; unresolved ids sort last, keeping the known colours stable as tags load in. Both `WalletTransactionCard` and `TransactionListItem` render them — one list showing tags while the other didn't would read as a bug — and each reads `cachedTagsProvider` **once per card build** rather than watching it from inside `TagDots`, which would rebuild every row in the list on any tag edit.

**Tag ids reach a transaction through the list response's sibling `tags` map, not through the transaction object.** `TransactionsDto.fromJson` merges `{externalId: [tagId]}` onto the matching rows via `Transaction.withTags` — the same post-parse enrichment `account`/`itemId` already use, and `@JsonKey(includeFromJson: false)` for the same reason. An absent map (older server) parses to untagged rows. Only ids cross the wire: a colour frozen onto a transaction goes stale the moment it is recoloured, exactly as `Transaction.categoryName` does, which is why `resolveCategoryDisplayName` exists.

**`Transaction`'s five `with*` methods now route through one private `_copyWith`.** They each used to restate all eighteen fields by hand, so adding a nineteenth meant five chances to drop it — and dropping `tagIds` from any one of them is invisible until a user toggles sadaqah on a tagged transaction and watches its dots vanish. A `_keep` sentinel distinguishes "set this to null" from "leave it alone", which a plain `?? this.field` copy cannot express; `test/models/transaction_tags_test.dart` pins every copy path.

`insightsTagScopeProvider` (`providers/insights_filter_provider.dart`) is a plain `Notifier`, **not** persisted: a filter is a way of looking at this month, not a setting, and coming back tomorrow to find every figure silently scoped to a tag chosen last week is how a user concludes the numbers are wrong. Same as the Wallet's own filter sheet.

*Whether it appears* is judged from the horizontal scroll extent of the **unfiltered** strip (`ScrollMetricsNotification`, `maxScrollExtent > 0`), and only re-judged while search is closed — filtering shrinks the chips, so judging while filtered would make the button vanish under the user's thumb the moment a query narrowed to a few chips. That rule has a benign hysteresis (once shown it stays until the content shrinks by about the button's width, which also stops it flapping at the threshold) and it costs one frame: the button slides in after the chips first lay out, which is why its arrival is an animation and not a snap. **A tap on a chip ends the search** (unfocuses, so the keyboard goes and the pie/Summary it just changed are what's on screen). **A slice picked on the pie that the filter is hiding closes the search first**, then scrolls to it — the same "never highlighted somewhere off-screen" rule the strip already had. **A new set of slices** (another month, Category ↔ Merchant, judged by bucket ids) resets the search, since a query typed against the old names would filter the new ones to nothing.

*Scrolling to a chip waits for the slot to stop moving* (`_slotMoving` / `_pendingReveal`): opening the search or the button arriving changes the strip's viewport width, and an `ensureVisible` aimed while it is still animating lands the chip up to the button's width off-target. It is queued and run from the animations' `onEnd`. `TextField.scrollPadding` asks for 160px below the field because the legend sits mid-page and would otherwise open behind the keyboard — **not verified on a device** (no simulator in this repo's workflow), so check the keyboard case first if it misbehaves.

The Summary's type sizes follow the rest of the app (title 15, values 15, labels 13, detail 11) — an earlier pass at 18/16/14 read as inflated next to the sibling cards. The Summary does not name the selected slice: the legend chip and the pie's callout already do, and a third label beside the title (it briefly had one, animated in and out) was noise.

The piece's Summary is one more key on `reportSummaryProvider` (`ReportSummaryKey.subcategoryId`, `GET /reports/summary?…&subcategoryId=`) and loads behind the same skeleton as a slice's — the chart and the list have already moved by then, since they need nothing more from the network. `selectedPiece` is only honoured if the loaded pieces actually contain it (a refresh can drop one), else the slice's Summary shows. Its share badge is the piece's share of the **flow**, wearing the piece's colour; the list rows give the share of the slice. Rows of `ReportSubcategorySection` are controls (≥48dp, `InkWell` on its own transparent `Material` so the ripple paints over the tint rather than under the card); the selected one is tinted in its piece's colour (instantly) and its name goes to the darker text colour. **Nothing in the Summary or the list is bold** — values are `w400` (they stand out by being darker than their labels), the share badge `w500`; a weight change on selection would also shift the text. A test that asserts the Summary "went back" to the whole flow must read the screen, not `summaryKeys.last`: that log records *fetches*, and the whole-flow and per-slice keys are already cached from earlier.

**Spending above income draws an `Overspent` source** (`_fullscreenFlow`, `overspentNodeId`): the shortfall `out − in` is one more bar on the left, in the negative red, feeding the hub. Without it the hub (as tall as what leaves it) is fed only at its top and the bulk of the picture flows out of nowhere — the bars don't balance and the left column is a small stub. It is **derived client-side, not reported by the server**, and is named for what it is: money that came from somewhere other than this month's income. Under half a cent is rounding and draws nothing.

Sizing (`computeSankeyLayout`) is one shared scale across all three columns (`globalColumnScale`), so the hub is exactly as tall as what flows through it. **The scale accounts for the minimum node height** (`_fitScale`): a node small enough to hit the floor is taken out at the floor and the rest share what is left. Sizing by `available / total` alone ignored the floor, so a long tail of tiny categories took more room than budgeted and the column ran off the canvas; the column's start offset likewise uses its *real* height, and the gap between nodes closes up (`columnGap`, down to nothing) when even the floors plus `nodeGap` will not fit — the fullscreen limit is 50 categories per branch. Heights are only exactly proportional when nothing is held at its floor, so a test that asserts proportions gives the canvas room.

**Taps must be instant, so the double-tap reset is hand-rolled.** The overview's "double-tap snaps a pinched view back" used `GestureDetector.onDoubleTap`, which makes the framework hold back *every* single tap for 300 ms to see whether a second is coming — fine for highlighting, sluggish for a tap that opens a category (and invisible to `pumpAndSettle`, which is how the drill-down tests found it). It is now detected on empty-space taps (`_sinceEmptyTap`), so a tap on a bar acts at once. The hub bar also dims with everything else when another node is selected (its gradient ignored the dim).

The kind sheet's **Split step** (`_SplitStep`, offered only for money that went out and not for a refunded purchase) says the share one of **two ways, never both**: typed (with "Split 2/3/4 ways" shortcuts and a refusal above the amount paid), or by ticking the credits that paid the rest back — ticking clears what was typed and typing clears the ticks, and the "Your share" tally at the top is always the answer (typed, or the amount less the ticked credits). The credits are the server's ranking (`fetchKindCandidates(..., TransactionKind.split)`); when theirs is not there the search field (debounced 350 ms, words and/or an amount — `25` finds 25.00–25.99) and "Look further back and ahead" go looking. A credit that would take the payments past the amount paid cannot be ticked; ticked rows stay on screen through a search that does not return them; a seed that did not carry its payments (a list row, a review card) learns them from the candidates (the ones already connected come back first, `kind == splitPayment` pointing at it) unless the person has already started choosing. It resolves to `KindChoice.split(splitShare:, splitPayments:)` — saved by the ordinary `applyTransactionKind` as **one** `PUT .../kind` (payment ids when any were ticked, the share otherwise), whose answer's `related` rows carry the payments' new state to every holder. The sheet is wrapped in `KeyboardSafeSheetHeight` (the split step has a field); `loadSplitCandidates` is the test seam beside `loadCandidates`.


**Seen / unseen and the review deck.** Everything is gated on `reviewModeProvider` (`ReviewMode`, seeded from `/auth/me`'s `reviewMode` via `applyFromSession`, written from Settings → Notifications' "Transaction review" row): with it `off`, no row is drawn unseen, holding a row does nothing, the detail sheet has no Seen switch and nothing is fetched. `Transaction.seen` defaults to `true` when absent. Unseen is the review queue — marking seen anywhere removes it from the deck.



**The deck is never opened on the app's own initiative — only tapping its push or its home card opens `/review`.** Opening the app (cold start or coming back to it) never pops it up by itself; `HomeScreen` carries no listener for this any more. The home card (server-owned, see `HomeNotificationStack`) is always the passive way to know something is waiting.

**The quick-action chips animate their own size, not just their label.** `_ChipControl`'s pill (shared by `CategoryRow`/`TagsRow` in `compact: true`) is wrapped in `AnimatedSize` (`kListItemMotion`, `easeOutCubic`) — a category picked, or a tag count changing from "Tags" to "3 tags", changes the label's width, and without this the pill (and, since it's a plain relayout rather than a transform, every sibling chip in the same `Wrap`) would snap to the new size instead of easing into it.

**Rules** get a "Review" row (Default / Always / Never → `RuleActions.flagForReview`) in the Then card, its subtitle naming what Default follows. A rule whose only action is review skips the apply-scope sheet, and a change to review alone is not part of `_actionsChanged`: review applies only to newly synced transactions, so "all transactions" would mean nothing.

**Theme:** `lib/config/theme.dart` — design system with `NafiaColors`, `NafiaGradients`, and `NafiaTheme.light`. Brand palette: blue-700 (#1D4ED8), gold (#C4962A), warm cream scaffold (#F7F3EC). Font: Plus Jakarta Sans via `google_fonts`.

The sign-in logic is `AuthFlow` (`services/auth_flow.dart`, HTTP client and token store injectable; `authFlowProvider`) so both screens share it, and `continueAfterAuth` (`providers/auth_flow_provider.dart`) is the one place a success is routed: `postAuthStep` — **new account** → paywall if not entitled, else connect a bank; **returning** → paywall if not entitled, else Home (the accounts step is advisory for a returning user). The connect step (`AccountSetupSlide`) is built on `TourSlide` with `connect.svg` and reached via `/onboarding?step=paywall|accounts`; the Plaid flow and its outcomes are unchanged. Reaching the join page records the tour as seen (`OnboardingService`), so a relaunch opens sign-in rather than replaying all five slides.

## Key provider patterns

Providers follow a consistent shape:

- `*State` class with `copyWith` + `initial()` factory
- `*Notifier extends Notifier<*State>` with a `fetch()` method for initial load
- Provider declared at file bottom as `NotifierProvider<..., ...>`

**Demand-driven fetches:** `accountsProvider` and `transactionsProvider` do **not** auto-fetch in `build()` — screens call `.fetch()` from `initState`. Both state classes carry `lastFetchedAt: DateTime?` and expose `isStale` (true if null or >60 s old). Always check `isStale` before calling `fetch()` in `initState` to avoid redundant calls on tab re-entry.

**Auto-fetching providers:** `spendingProvider`, `budgetsProvider`, `goalsProvider`, and `recurringStreamsProvider` fetch on first watch and are invalidated/refetched by `refreshAfterSync` whenever `SyncStatusNotifier` sees the server's revision move. `insights_provider.dart` uses `FutureProvider.family<T, DateTime>` for month-keyed data (`spendingBreakdownProvider`, `monthlySnapshotProvider`).

**Derived providers:** `spendingOverviewProvider` merges spending categories with budgets into sorted `SpendingBudgetItem` objects. `categoriesProvider` derives from `categoriesConfigProvider` (see Config sync above); `categoryNamesProvider` still derives from `authProvider`. `currentMonthlyApiSummaryProvider` returns the API value and falls back to the locally-computed `currentMonthlySummaryProvider` while loading/erroring.

## Flutter development standards

**Architecture & code quality**

- Enforce strict null safety; no `!` force-unwraps without a proven non-null guarantee
- Use `const` constructors everywhere possible to minimize widget rebuilds
- Wrap expensive subtrees in `RepaintBoundary` when they repaint independently (especially `AnimatedBuilder`/`AnimatedScale` wrappers for skeletons and press animations)
- Prefer widget composition over inheritance; extract reusable widgets early
- `insights_screen.dart` (~2200 lines) and `wallet_screen.dart` (~1700 lines) contain many private widget classes defined inline. When adding substantial new UI to these files, extract to `lib/widgets/` or a feature subfolder instead.

**State management (Riverpod)**

- Keep `Notifier` classes thin — endpoint calls live in the per-domain classes in `lib/services/api/` (`TagsApi`, `GoalsApi`, `SadaqahApi`, ...), not in providers. They are `part`s of `lib/services/api_service.dart`, so one import covers them and they share its HTTP helpers. A failed call throws `ApiException` (`services/api_exception.dart`): branch on `statusCode`, and `toString()` is always safe to show. Requests go through one `PersistentHttpClient` (connection reuse, 30 s timeout) installed in `main()`.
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
- **The "add" affordance on a list screen is `FloatingAddButton`** (`widgets/floating_add_button.dart`) — a circular brand-colored button with a soft shadow, icon-only, never a square/rounded-square `FloatingActionButton` and never `.extended` with a text label. Pass it straight to `Scaffold.floatingActionButton` (Categories, Rules) or position it manually via `Positioned` inside a `Stack` body when the screen already needs one for other overlays (Budget, Goals). `AccountsScreen`'s link-account FAB predates this widget and still uses a plain rounded-square `FloatingActionButton` — don't copy it; it's the one exception, not the pattern.
- **`NafiaTheme`'s global `outlinedButtonTheme` defaults every `OutlinedButton` to `minimumSize: Size(double.infinity, 52)`** — full width, meant for the app's primary/destructive full-width actions (e.g. `OutlinedButton.icon` for "Delete category"/"Delete rule", which lean on this default rather than setting their own). Any `OutlinedButton` meant to be a compact, secondary, content-sized button (a "Retry" action, an inline CTA) must override `minimumSize` explicitly in its own `OutlinedButton.styleFrom(...)` or it silently inherits the full-width default and renders as a banner stretching edge to edge — this bit `FetchErrorState`'s Retry button, which now sets `minimumSize: const Size(64, 48)`.
- **Every toggle in the app is `NafiaSwitch`** (`widgets/nafia_switch.dart`), never a bare Material `Switch`. Both themes alias `colorScheme.surfaceContainerHighest` to their own `muted` color, so an unstyled Switch's default OFF track renders the _exact same color_ as any `context.nc.muted` container — a genuinely invisible toggle, not just low-contrast, since most switches in this app sit on a muted row background. `NafiaTheme`'s `switchTheme` catches a stray bare `Switch` as a safety net, but it's built from static colors (no `BuildContext` at `ThemeData` construction time) so it can't be theme-perfect the way `NafiaSwitch` is — always reach for the widget, not the theme fallback. `NafiaSwitch` is custom-drawn (`AnimatedContainer`/`AnimatedAlign`, not a wrapped Material `Switch`) specifically because Material's own thumb-slide duration is a hardcoded internal constant with no public parameter — `NafiaSwitch.duration` (260ms) is the one place the whole app's slide speed is set. For a labeled toggle row (title + subtitle + switch on a muted background), use `SwitchRow` (`widgets/switch_row.dart`) rather than composing one by hand — the whole row is the tap target, not just the switch, via an outer `InkWell` plus an `IgnorePointer`-wrapped `NafiaSwitch` (so a tap landing on the switch itself doesn't double-toggle alongside the row's own handler).
- **Full-screen pages reached via `context.push` (outside the shell) use `NafiaAppBar` (`widgets/nafia_app_bar.dart`) as their `Scaffold.appBar`, not a hand-rolled `AppBar` and not a header row in the body.** It bakes in the whole pattern — `backgroundColor: context.nc.scaffold`, `surfaceTintColor: Colors.transparent`, `elevation: 0`, the `Icons.arrow_back_ios_new_rounded` size-18 back chevron (tap → `Navigator.maybePop`, override with `onBack`), an 18px `w800`/`-0.5` left-aligned title, and crucially `centerTitle: false`. That last one is why the widget exists: `NafiaTheme`'s `appBarTheme.centerTitle` defaults to `true`, and every screen that hand-rolled its `AppBar` had to remember to override it — `RoundUpsScreen` didn't, and rendered a centered title unlike the rest of the app. Pass `titleSize: 17` for the one-level-deeper editor screens (`CategoryEditorScreen`/`RuleEditorScreen`). A secondary header-level action (a display toggle, a filter icon, the editor screens' delete `IconButton`) goes in `actions`; the screen's _primary_ submit action (Save, Create) does not — see `SaveBar` below. Reach for a bare `AppBar` only when a screen genuinely needs something the widget doesn't expose (e.g. `GoalDetailScreen`'s `SliverAppBar`).
- **An editor screen's primary submit action is `SaveBar` (`widgets/save_bar.dart`) pinned to the bottom, not a `TextButton` in the AppBar `actions`.** A top-corner text action is low-visibility and easy to miss; `SaveBar` is a full-width brand `ElevatedButton` (rounded 14, elevation 0 — the same button style `GoalFormSheet`'s submit button uses) docked at the foot of the screen, inside a `Column([Expanded(ListView(...)), SaveBar(...)])` rather than the `ListView` itself, so it stays visible without scrolling. `topBorder`/`backgroundColor` let a screen merge it with whatever sits directly above instead of drawing two stacked bars; `RuleEditorScreen` and `CategoryEditorScreen` both use the defaults (scaffold background, top border) since nothing sits above the bar. `enabled` drives the button's disabled state (e.g. an empty name field, or a rule's `_validationError`) — don't also gate the AppBar back button or block the form itself.
- **Never write `SliverFillRemaining(hasScrollBody: false, child: Center(child: ...))` directly in a screen nested inside `ScaffoldWithNavBar`.** Because that shell uses `extendBody: true`, the branch screen's viewport reports the full device height including the space physically behind the nav bar, so a bare `Center` sits visually low. Use `NavAwareEmptyState` (`lib/widgets/navigation/scaffold_with_nav_bar.dart`) instead — it centers content in the space actually visible above the nav bar via `context.navBarClearance`. This applies to any empty/error state list placeholder in Wallet, Deen, Insights, etc.
- **Any scrollable (`ListView`/`CustomScrollView`) directly inside a screen nested in `ScaffoldWithNavBar` must end its bottom padding with `context.navBarClearance`, not a bare constant** (e.g. `EdgeInsets.only(bottom: context.navBarClearance + 8)`, not `EdgeInsets.only(bottom: 40)`). `navBarClearance` alone is already the full mandatory clearance needed to clear the pill — any constant added on top is pure aesthetic breathing room, so keep it small (~8, not the app's older +20/+24 convention) when the scrollable's last item is a single visually-bounded card (a chart, a summary card): the padding plus the card's own rounded/shadowed edge reads as a much bigger gap than the same padding trailing a long list of plain rows. Reusing an old pre-fix literal (e.g. `+ 40`) double-pads and leaves a noticeably oversized gap below the last item. Same root cause as the empty-state bullet above — `extendBody: true` means the floating nav pill visually overlaps the bottom of the scroll content instead of pushing it up — but here the symptom is different and easy to miss in review: the screen _looks_ fine until a user actually scrolls to the very end, where the last card/chart sits partly or fully behind the pill with no way to scroll further to reveal it. `accounts_tab.dart`, `transactions_tab.dart`, and `recurring_tab.dart` all get this right; the Reports screen's `cash_flow_tab.dart`/`breakdown_tab.dart` originally shipped with a bare `bottom: 40` and needed the same fix after users reported the last chart being uncroppable no matter how far they scrolled — grep for `EdgeInsets.only(bottom: \d` (or similar bare bottom-padding literals) on any new screen under this shell before shipping it.
- **Use `showConfirmationSheet` (`lib/widgets/confirmation_sheet.dart`) for all destructive confirmations.** Pass `destructive: true` for delete/remove actions (renders the confirm button red). Returns `Future<bool?>` — `true` means confirmed. Call it from `VoidCallback` contexts using `.then((confirmed) { if (confirmed == true) ... })`.
- **Always use skeletons instead of `CircularProgressIndicator` when loading list/card data.** Build a dedicated `*Skeleton` widget that matches the shape of the real card (same dimensions, rounded rects filled with `NafiaColors.borderLight`, animated opacity 0.35→0.75 at 900 ms repeating). See `TransactionSkeleton` in `lib/widgets/transaction_skeletons.dart` as the reference pattern. Never show a spinner for data that will render as a list or grid.
- **A skeleton standing in for a single piece of _text_ (a headline figure, a label, a value) uses `SkeletonText` (`lib/widgets/skeleton_text.dart`), never a hand-sized `Container(width: …, height: …)`.** A hardcoded box is never quite the text's real box — the height in particular — and the mismatch reads as a vertical jump every single time the value loads in. `SkeletonText` lays out an invisible `sample` string in the _exact_ `TextStyle` the real `Text` will use, so it reserves the true line box (line-height multiplier, ascent/descent and all) and the swap shifts nothing; the visible pulse sits inside that box at `widthFactor` × `heightFactor`. Pass `sample` the same _shape_ as the real value (`r'$00,000.00'` for a currency amount, a representative label string otherwise), and `color: Colors.white` + a gentler `minOpacity`/`maxOpacity` (≈0.20–0.45) when it sits on a dark/branded surface (the Home hero, the blue "Your Sadaqah" card) rather than the `borderLight` default. `SkeletonParagraph` is the multi-line variant for a block of body text. The underlying pulse is `SkeletonPulse` — reach for it directly only when you already have an exactly-sized box to fill (e.g. a card-shaped skeleton). `test/widgets/skeleton_text_test.dart` pins the zero-layout-shift guarantee: a `SkeletonText` and the `Text` it replaces measure to the same `Size`. The old per-widget copies of this (`_TextLineSkeleton`/`_ShimmerBox` in `home_widgets.dart`, the inline `AnimatedBuilder` box in the Sadaqah total card) were all folded into it — do not reintroduce a bespoke one.
- **A paginated list's next page starts loading `kLoadMoreItemThreshold` items before the end, not when the user hits the bottom edge.** `transactions_tab.dart`'s `shouldTriggerLoadMore` (a standalone, unit-tested function — `index == totalItems - threshold`) is the reference: `ListView.builder`'s own `itemBuilder` calls it for the item index currently being built, and fires the fetch (deferred to `WidgetsBinding.instance.addPostFrameCallback`, never called inline mid-build) once it's within that many rows of the end. Pair with a wider `cacheExtent` (e.g. `700`) — the default (~250px) only builds items just past the viewport edge, which would fire the trigger at essentially the same moment a naive "distance from bottom" scroll check would; a wider cache extent gets the trigger index _built_, and thus fires the fetch, several rows before the user actually scrolls there. The loading page itself still renders as trailing skeleton rows (`TransactionSkeleton`, appended to the list while `isLoadingMore`), so by the time the user reaches them they're either already replaced by real data or still visibly loading — never a bare list that silently grows.
- **Skeletons on first load only — never on refresh.** When a screen already has data and the user triggers a pull-to-refresh, keep showing the existing content until new data arrives. Only show skeletons when there is no data yet (e.g. `isLoading && items.isEmpty`). In the provider's `fetch()`, preserve `transactions` and `total` during refresh — only clear them if they are empty/null. For summary cards (e.g. a total amount card), the skeleton covers only the changing value (the amount), not the whole card frame — use `SkeletonText` for that value (see the bullet above), gated on `isLoading && value == null`.
- **A small, provider-driven list animates its rows in and out — it never snaps to a new length.** `AnimatedSliverList<T>` (`widgets/animated_sliver_list.dart`) is the standard: give it `items`, a `keyOf` identity extractor and an `itemBuilder`, and a row **slides + fades in** when its key first appears (a create, a status flip that moves it into this list) and **collapses out** when its key disappears (a delete, a settle) — an in-place field change (a contribution, a rename) just rebuilds that row with no animation, because its key didn't change. It holds every row in the tree at once (plus, briefly, the ones on their way out), so it is for a handful of rows — Amanah's outstanding debts/loans and anything shaped like it — **not** a replacement for `PaginatedSliverList`, which stays the tool for long, lazily-revealed lists. Rows present at first mount are _not_ staggered in, and the empty ↔ first-row boundary is deliberately left to the caller (that transition usually swaps the whole surrounding layout — an overview card, a section label, an empty state — so animating the row alone there reads worse). The motion itself lives in `AnimatedListSlot` (the same `SizeTransition` + `FadeTransition` + small `SlideTransition` on 260ms `easeOutCubic` — `kListItemMotion`, equal to `NafiaSwitch.duration` — that the rule editor's `_AnimatedConditionSlot` established); reach for `AnimatedListSlot` directly for a `Column`/`ListView` that manages its own keys, and for `AnimatedSliverList` when a sliver list can hand over the diffing. `test/widgets/animated_sliver_list_test.dart` pins insert, collapse-then-remove, no-animation-on-field-change, and a row re-added mid-exit springing back open.
- **A failed fetch gets `FetchErrorState` (`widgets/fetch_error.dart`), never a silent gap or content built from possibly-stale/incomplete data.** Icon-in-a-circle, title, subtitle, and an explicit "Retry" button — a swipe-to-refresh gesture alone isn't a substitute (not discoverable, and not even available in a fixed-height sheet), so pass `onRetry` even in a `RefreshIndicator`-wrapped screen (`TransactionsTab`'s `_ErrorPlaceholder` does both). Default copy keeps the app's established voice ("Looks like the server went on Umrah." / "...inshaAllah."); override `title`/`subtitle` per call site when it helps to be specific. The transaction detail sheet (`showTransactionDetail`) is the canonical example of the full state machine this pairs with: skeleton while `_future` is pending, `FetchErrorState` if it fails, real content only once it actually resolves — never render the interactive, editable card from seed/stale data on a failed fetch, since every action row (category, tags, type, goal link, note) independently hits the network to save and would just trade one failure for several. Applied app-wide (Goals, Rules, Budget, Categories, Deen, Insights, Accounts) — a provider that tracks an `error` field is not enough on its own, the _screen_ has to actually branch on it separately from the empty-list case, or a load failure just renders as "you have none of these yet." Compact contexts that can't fit the full icon+title+subtitle+button (a Home bento tile) use a lighter icon+label treatment instead, but still need _some_ error/retry affordance rather than silently rendering the "no data yet" copy or nothing at all. `CategoriesNotifier.retryLoad()` (`providers/categories_provider.dart`) is the one non-obvious case: categories are normally read-only-reflects-cache (the actual fetch is `ConfigSyncService.reconcile`, driven passively by `AuthNotifier`, with no loading/error state exposed anywhere), so `retryLoad` is a self-contained fallback `CategoriesNotifier` runs itself — on `_init` when there's no cache yet, and from the Categories screen's own Retry button — the one path where this provider tracks loading/error explicitly.
- **Genuinely no data (as opposed to a load that failed) gets `EmptyStatePlaceholder` (`widgets/empty_state_placeholder.dart`), not a bespoke bordered card or a one-off `Column` of icon+text.** Same icon-in-a-muted-circle / title / optional-subtitle shape as `FetchErrorState`, minus the Retry button — the two are siblings: `FetchErrorState` for "the fetch failed," `EmptyStatePlaceholder` for "the fetch succeeded and there's nothing there." Centered, so wrap it in `Center` (inside `NavAwareEmptyState` for a shell-nested `CustomScrollView`, or a plain `SliverFillRemaining(hasScrollBody: false, child: Center(...))` for a pushed screen outside the shell, e.g. `CategoryDetailScreen`'s "No transactions yet") rather than letting it sit pinned wherever it falls in a `SliverToBoxAdapter`/`ListView`. `subtitle` is optional — omit it for a short, self-explanatory title. Reach for this on any _new_ empty state; existing bespoke ones (`CategoryEmptyBox`'s bordered-card shape, still used for `CategoryDetailScreen`'s transactions-load error) haven't all been migrated, so don't assume every empty/error box in the codebase already follows this.
- **A message that must stay visible regardless of what's already open (a confirmation from inside a sheet, an error while a dialog is up) uses `showTopToast` (`widgets/top_toast.dart`), not `ScaffoldMessenger.of(context).showSnackBar`.** A plain `SnackBar` is tied to whichever `Scaffold`/route showed it and has no always-on-top surface of its own — `ScaffoldMessenger` only ever presents it on the nearest _registered root_ `Scaffold` (Flutter SDK's own scaffold.dart), so calling it from inside an already-open `showModalBottomSheet`/dialog shows the message on the screen _underneath_ that sheet, invisible until the sheet closes. `transaction_detail_sheet.dart` is the reference: every one of its status messages (category/sadaqah/goal-link/note failures, the "Always categorizing…" rule-creation confirmation with its "View rule" action) fires from _inside_ the sheet itself, so a plain SnackBar there is always hidden — `showTopToast` inserts straight into the root `Overlay` instead, so it paints above whatever's on screen at the moment it's shown. It mirrors `NafiaTheme`'s own `snackBarTheme` colors/shape so it reads as the same notification, not a visually distinct one. Pairs with `SnackBarClearingNavigatorObserver` (`router/`, registered on `goRouter`), which dismisses both a plain SnackBar and a `showTopToast` when a _later_ route opens on top of it — the two together mean a notification is never left invisibly "active" behind whatever's currently on screen, at show time or after.
  - **Toasts stack, they don't replace each other.** Calling `showTopToast` while others are showing adds it above them (newest closest to the bottom, where it visually enters from — older ones get pushed up), so one message never silently cuts another off. The one exception: calling it again with the exact same `message` as an already-showing toast doesn't stack a duplicate, it just resets that toast's dismiss timer — a repeated identical message means "still true," not "say it twice." `dismissTopToast()` (no args) clears the whole stack at once, which is what `SnackBarClearingNavigatorObserver` calls.
  - **Renewal also revives a toast that's mid-exit-animation**, not just fully-active ones — its auto-timer can have already fired a moment before the renewal call arrives (the two are on separate, uncoordinated timers), and matching only non-dismissing entries would miss it, spawning a second, genuinely-duplicate toast right as the first fades away. `_ToastEntry.dismissGeneration` (bumped every time `_dismiss` actually starts a new exit cycle) is what makes this safe against a _second_ subtlety: reviving, then dismissing again, leaves the entry `dismissing: true` for a second time, which looks identical to the stale first cycle's own scheduled-removal callback unless that callback also checks it's still looking at the generation it started with — without it, the _first_ cycle's removal fires during the _second_ cycle's exit animation and yanks the toast out early.
  - **`_ToastItem.didUpdateWidget` detects a dismiss transition against its own `_wasDismissing` field, never `oldWidget.entry.dismissing`.** `_ToastEntry` is a mutable object shared by reference between rebuilds — `_dismiss` flips `dismissing` on the entry itself and only then triggers the rebuild, so by the time `didUpdateWidget` runs, `oldWidget.entry` and `widget.entry` are the _same_ object and `oldWidget.entry.dismissing` already reads the post-mutation value too. Comparing against it can never detect a transition, so `_controller.reverse()` never fires — a toast just sits at rest, fully visible, until the removal timer yanks it out of `_toasts` with no animation at all (this was a real, shipped bug: dismissing looked like an instant vanish instead of a sink-and-fade). The fix is a plain local `bool` snapshotted _before_ the mutation is observed.
  - **Every toast has a close (×) button** (a compact `IconButton`, deliberately below the usual 48dp minimum — a toast already self-dismisses, so this is a shortcut for cutting that short, not the primary way to act on it) alongside any `actionLabel`, right-aligned as the last element in the row.
  - **Enter/exit is `SizeTransition` + a pixel `Transform.translate` rise + `FadeTransition` per toast** (grow/shrink, a 14px rise/sink, and fade, all sharing one `AnimationController` — `kTopToastEnterDuration` 260ms in, `kTopToastExitDuration` 220ms out, both exported so tests can pump exactly past them). `SizeTransition` is what makes a stack of toasts _reflow_ smoothly when one dismisses out from the middle — the dismissed one's allocated space shrinks to zero in step with its own fade-out, so any toast still above it visibly glides into the gap instead of snapping. The rise is a fixed-pixel `Transform.translate` wrapped _around_ the `SizeTransition`, not a `SlideTransition` nested inside it — nesting it inside was tried first and the motion was nearly invisible, because `SizeTransition` clips its child to a growing/shrinking window and a translate inside that clip mostly just moves content in and out of a space too small to show it yet; translating the box the reveal has already produced keeps the rise visible for the animation's whole length. A dismissed toast stays in the stack (marked internally, still animating) for exactly `kTopToastExitDuration` before it's actually removed, so by the time it's gone it's already invisible — removing it earlier would cause the exact snap this is built to avoid.
  - **The toast (and `NafiaTheme`'s default `SnackBarThemeData`, in both light and dark) uses `NafiaColors.brandDeep` as its background** — not a generic near-black — with the close button and any `actionLabel` in `NafiaColors.gold`, the app's second brand accent. A toast/snackbar is treated as one fixed "chip" surface rather than something that inverts with the theme, so it reads as distinctly Nafia's in both modes.
- **A dismiss-forever explainer banner is `DismissibleInfoBanner`** (`widgets/dismissible_info_banner.dart`), never a bespoke one-off service class + hand-rolled card. Give it a stable, unique `storageKey` — it owns the persisted dismissal itself (a `SharedPreferences` bool at `dismissed_banner_<key>`), replacing the pattern behind `AmanaAboutCardService`/`SadaqahBannerService` (two near-identical single-bool-flag services that predate this widget; do not add a third). It wraps its content in `AnimatedBanner` (`widgets/animated_banner.dart`) for the app's shared fade/slide/collapse motion, so always mount it unconditionally (never behind an `if`) — `AnimatedBanner` needs to stay in the tree to play its exit animation, and the widget itself renders nothing once dismissed or before the persisted flag has loaded. The card is the app's standard opaque surface — `glassSurfaceDecoration` (flat fill, soft shadow, **no tinted fill and no stroked border**, which is what made it read as a stock alert box next to the goal cards and Home tiles) — with a `GlassIconBadge` icon, a 14px title and 12px body (the same title/subtitle scale as `GroupedActionRow`, `SwitchRow` and the Home notification cards — do not go smaller). `InfoBannerPreset` (`info`/`warning`/`success`/`danger`/`gold`) picks only the accent colour of that badge — `warning` reads as a cautionary disclaimer (e.g. `GoalsScreen`'s "goals are virtual, don't affect real balances" banner), `info`/`gold` as a plain FYI. See `screens/goals_screen.dart` for the reference call site.
- **A chart readout must stay on screen: every fl_chart `touchTooltipData` sets `fitInsideHorizontally: true` and `fitInsideVertically: true`.** fl_chart defaults both to `false`, so a touch near a chart's edge otherwise puts half the bubble off the display — the net-worth line, budget burn and budget history charts all had exactly this, and each now has a test pinning the flags. `Tooltip`/`ChartTooltip` already keep themselves on screen, and the Reports pie's callout is placed inside its own box (`placeDonutCallout`).
- **Every chart readout (the bubble that names a bar segment, slice or point) is built from `ChartTooltip` / `ChartTooltipStyle`** (`widgets/chart_tooltip.dart`) — never a bespoke `Tooltip`, a hand-rolled bubble, or fl_chart's default tooltip colours. This is a rule for any new chart, not a description of the current ones. Look: a fixed dark scrim, white text, radius 8, never theme-adaptive (`context.nc.textPrimary` inverts to near-white in dark mode and would hide the white text). Two ways in, depending on who draws the chart: for regions **we paint ourselves** (the cash-flow month bars, the Allocation bar) wrap the region in `ChartTooltip(message:, child:)`, a tap-triggered `Tooltip` that **stays up for `ChartTooltipStyle.showDuration` (5s)** — `Tooltip`'s own 1.5s default is gone before a thumb has left a thin bar; for **fl_chart** charts (net-worth line, budget history bars, the donut callout bubble) read `ChartTooltipStyle.scrim`/`radius`/`decoration` and use white text in `touchTooltipData`. fl_chart draws those itself and holds them for as long as the touch/selection lasts, so the 5s only governs `ChartTooltip`. Don't override `showDuration` per call site — change the constant so they all move together. Message format for a segment is `Label · amount · share` (`Expenses · €4,595 · 494%`); an incomplete figure reads `—`, same as everywhere else. The Cash Flow tab's **Allocation bar has no legend**: it restated the Income tile's figure directly beneath it, so colour moved to a small dot on the Spent/Sadaqah/Net saved tile labels (`AllocationColors`, `_TileLabel` in `monthly_snapshot_card.dart` — shifted back by half its own width so the label never moves off its tile's centre) and each segment's amount + share of income is a `ChartTooltip` on touch. The tooltip's percentage is the true share of income (494% on an overspent month) even though the bar re-normalizes to relative widths. **Income is the bar, and savings is its last segment.** In a month that saved, the bar is exactly income wide and ends in a green **Saved** segment; in an overspent month the bar grows past income to fit everything that left, income becomes a labelled tick on it (`allocation-income-tick`, with its own `ChartTooltip`), the stretch beyond the tick is faded. The subtitle is one static line ("Where this month's income went") in every state — it used to turn into "€X more went out than came in" on an overspent month, which restated the Net saved tile beside it. This replaced the idea of a second income-vs-expenses bar, which would have restated the two figures the tiles above already print. **Saved is the server's `netFlow`, not `income − expenses − sadaqah` recomputed client-side** — the two differ whenever a donation was paid from outside a linked account (the server's `sadaqah` counts it, its `netFlow` cannot see it), and the segment must never disagree with the Net saved tile printed above it; Net saved gets its dot only when there is a Saved segment to key (`netFlow > 0`); Income never gets one. **Debt is not a segment** — it is a balance owed rather than something this month's income went to, and as a segment it swallowed Saved for exactly the users with debt (€5,000 in, €3,000 out, €3,377 owed read as a blown month instead of one that saved €2,000). It is a **3px hairline under the bar** (`allocation-debt-lane`), drawn in the 4px `reachBelow` strip the touch layer already reserved — so it adds no height in any month, with or without debt, and nothing below the card moves when the separately-fetched debt lands (it fades in on an `AnimatedOpacity`; the lane's space is permanent, only its ink is not). It shares the bar's scale, which makes income the reference: debt running past the income tick (or off the end of the bar, in a month that saved) is more than a month's income. A debt longer than the whole bar stops at the edge and fades over its last 20px — the cue for "continues" — so it never reads as landing on exactly 100%; with no income at all it is likewise full-length and fading, and its tooltip drops the "% of income". Touching it (`Debt owed €3,377 · 363% of income`) works over the lane's own length, reaching 6px up into the bar's lower edge because a 3px line alone cannot be hit; the income tick's target sits above it, so the tick stays touchable where the two cross. It replaced a text line under the bar ("Debt owed …"), which cost ~20px of height only in debt months and jumped the layout when it arrived. The bar's touch layer is a second `Row` over a 32px box (`reachAbove`/`reachBelow`) because the painted bar is 12px — both rows are built from one flex list so a touch always lands on the segment it sits over.
- **Deen screen body uses `ColoredBox(color: NafiaColors.scaffold)` with no rounded top corners**, matching the Insights screen pattern. Do not wrap the body in a `Container` with `BorderRadius.vertical(top: Radius.circular(28))` — that rounded treatment is reserved for the Wallet screen.
- **All `showModalBottomSheet` calls must adapt to dark mode.** Set `backgroundColor: context.nc.surface` on the `showModalBottomSheet` call itself (preferred), OR set `color: context.nc.surface` on the inner `Container`/`BoxDecoration` if using `backgroundColor: Colors.transparent`. Never use `Colors.white` or hardcoded hex colors for sheet backgrounds. Drag handles must use `color: context.nc.border`. Text fields inside sheets must use `fillColor: context.nc.muted`. See `lib/widgets/confirmation_sheet.dart` as the canonical reference.

**Testing**

- Widget tests for all custom widgets with non-trivial layout logic
- Use `flutter_test` golden tests for design-critical components
- Mock the API classes at the provider layer in tests, not via HTTP interception (an `http.runWithClient` test is the exception, see `test/services/donor_profile_required_test.dart`)

## Dev environment note

`AppConfig` picks its base URL from the `ENV` dart-define (`prod`, `dev`, or `local`; see `lib/config/app_config.dart`). `dev` (the default for `flutter run`) points at the stable `https://dev.nafia.io/api` server. `local` points at `AppConfig._localUrl`, an ngrok tunnel for testing against a backend running on your own machine — update that constant when the tunnel URL changes.

**Settings → Notifications has an Email section with "Monthly goals email"** (`GoalEmailsRow`, `goalEmailsProvider`: read from `/auth/me`'s `goalEmailsEnabled`, on when absent; optimistic `PUT /auth/me/goal-emails`, reverts with a toast on failure; reset on logout). It is independent of push permission. Tests that count `SwitchRow`s on that screen must exclude it.

**Cancelled receipts.** A receipt whose gift was refunded or reversed arrives with `status: CANCELLED` and a `cancelReason`; `TaxReceiptRow` shows it muted with a struck-through amount and a "Cancelled" tag, `showTaxReceiptSheet` replaces the download button with the reason, and the server leaves it out of the year totals and refuses its download (409). Typed-in addresses (`addressSearch: false`) open the form directly; `PostalCodeFormatter` formats a Canadian code or a US ZIP as it is typed.
