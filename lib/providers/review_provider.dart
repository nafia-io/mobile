import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/review.dart';
import '../models/transaction.dart';
import '../services/api_service.dart';
import 'notifications_provider.dart';
import 'transaction_edits.dart';
import 'transactions_provider.dart';

// ── Mode ──────────────────────────────────────────────────────────────────────

/// What the user reviews. Seeded from `/auth/me` (so the transaction list
/// knows whether to draw seen/unseen from the first frame). Review is on for
/// every account by default and no screen changes it any more — the
/// "Transaction review" row in Settings → Notifications is only the push
/// (`NotificationTopic.review`). [ReviewMode.off] everywhere means the whole
/// feature is invisible.
class ReviewModeNotifier extends Notifier<ReviewMode> {
  @visibleForTesting
  Future<ReviewMode> Function(ReviewMode) setApi = ApiService.setReviewMode;

  @override
  ReviewMode build() => ReviewMode.off;

  void applyFromSession(ReviewMode mode) => state = mode;

  /// Optimistic: the Settings choice moves at once and goes back on failure.
  /// Returns whether the server accepted it.
  Future<bool> set(ReviewMode mode) async {
    final previous = state;
    if (previous == mode) return true;
    state = mode;
    try {
      state = await setApi(mode);
      // Coming from off the server marks everything seen, and going to off
      // retires the home card — either way what the deck and the list hold is
      // stale now.
      ref.invalidate(reviewQueueProvider);
      unawaited(
        ref.read(transactionsProvider.notifier).fetch().catchError((_) {}),
      );
      unawaited(
        ref.read(notificationsProvider.notifier).fetch().catchError((_) {}),
      );
      if (mode.isOn)
        unawaited(ref.read(reviewQueueProvider.notifier).refresh());
      return true;
    } catch (_) {
      state = previous;
      return false;
    }
  }
}

final reviewModeProvider = NotifierProvider<ReviewModeNotifier, ReviewMode>(
  ReviewModeNotifier.new,
);

// ── Queue ─────────────────────────────────────────────────────────────────────
///
/// The deck is never opened on the app's own initiative — only a tap on the
/// push notification (or the server-owned "to review" home card) opens
/// `/review`. There is deliberately no "has this device already seen the
/// newest one" bookkeeping any more: that machinery existed only to drive an
/// auto-open, and removing the auto-open removed the only reason for it.

class ReviewQueueState {
  /// Cards still to review, top of the deck first.
  final List<Transaction> cards;
  final int remaining;
  final int? newestId;
  final int? nextCursor;
  final bool loaded;
  final bool isLoading;
  final bool isLoadingMore;
  final String? error;

  /// Most recent last. What Undo puts back.
  final List<Transaction> reviewed;

  /// When the first page last landed — the deck refetches on open when this is
  /// old (a push tapped hours after the warm-up), and not when it is fresh (the
  /// deck the warm-up itself just auto-opened).
  final DateTime? loadedAt;

  /// True while a swipe (or "mark all") is not yet confirmed by the server:
  /// waiting in the batch, or on its way. The deck being empty is only a
  /// *claim* of completion until this is false — the screen holds the
  /// finish beat open on it instead of closing over a write that may still
  /// fail.
  final bool saving;

  /// Bumped each time a write fails for good and its cards were put back on
  /// the deck, so the screen can say so (a counter rather than a flag: two
  /// failures in a row are two things to say).
  final int saveFailures;

  const ReviewQueueState({
    this.cards = const [],
    this.remaining = 0,
    this.newestId,
    this.nextCursor,
    this.loaded = false,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
    this.reviewed = const [],
    this.loadedAt,
    this.saving = false,
    this.saveFailures = 0,
  });

  static const _keep = Object();

  ReviewQueueState copyWith({
    List<Transaction>? cards,
    int? remaining,
    Object? newestId = _keep,
    Object? nextCursor = _keep,
    bool? loaded,
    bool? isLoading,
    bool? isLoadingMore,
    Object? error = _keep,
    List<Transaction>? reviewed,
    DateTime? loadedAt,
    bool? saving,
    int? saveFailures,
  }) => ReviewQueueState(
    cards: cards ?? this.cards,
    remaining: remaining ?? this.remaining,
    newestId: newestId == _keep ? this.newestId : newestId as int?,
    nextCursor: nextCursor == _keep ? this.nextCursor : nextCursor as int?,
    loaded: loaded ?? this.loaded,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    error: error == _keep ? this.error : error as String?,
    reviewed: reviewed ?? this.reviewed,
    loadedAt: loadedAt ?? this.loadedAt,
    saving: saving ?? this.saving,
    saveFailures: saveFailures ?? this.saveFailures,
  );

  bool get canUndo => reviewed.isNotEmpty;

  bool isFresh(DateTime now) =>
      loaded &&
      loadedAt != null &&
      now.difference(loadedAt!) < const Duration(seconds: 30);
}

/// The review deck's data: the queue, what has been swiped, and the batch of
/// "seen" writes on their way to the server.
///
/// Swipes are **optimistic and batched**: a card leaves the deck the instant it
/// is thrown, and the write joins a short-lived batch ([batchDelay]) so a fast
/// run of swipes costs one request rather than one per card. Undo takes a card
/// back out of the batch if it hasn't gone yet, and otherwise marks it unseen
/// again. [flush] sends whatever is waiting and is called when the deck closes.
class ReviewQueueNotifier extends Notifier<ReviewQueueState> {
  @visibleForTesting
  Future<ReviewQueuePage> Function({int? cursor}) fetchApi = ({int? cursor}) =>
      ApiService.fetchReviewQueue(cursor: cursor);
  @visibleForTesting
  Future<int> Function(List<String>, {required bool seen}) seenApi =
      ApiService.setTransactionsSeen;
  @visibleForTesting
  Future<int> Function() acknowledgeAllApi = ApiService.acknowledgeAllReview;
  @visibleForTesting
  Duration batchDelay = const Duration(milliseconds: 600);

  /// Re-reads the home feed — the server retires (or restores) the "to review"
  /// card, so the home stack has to ask again for it to change.
  @visibleForTesting
  late Future<void> Function() refreshHomeCards = () =>
      ref.read(notificationsProvider.notifier).fetch();

  Future<void>? _inFlight;
  final Set<String> _pendingSeen = {};
  Timer? _batchTimer;

  /// Write requests (a flush, "mark all") currently on the wire. With
  /// [_pendingSeen] this is what [ReviewQueueState.saving] reports.
  int _writesInFlight = 0;

  /// Bumped by [flush] and by [undo]'s "already sent" path, each right
  /// before its own `seenApi` call — and checked again when that call
  /// resolves. Guards against exactly one race: `undo` on an item a flush
  /// has *already sent* (so it's no longer in [_pendingSeen] for `undo` to
  /// simply pull back) starts its own request to reverse it, but the
  /// earlier flush's own response can still land after that — with a
  /// `remaining` count from *before* the undo. Without this, that stale
  /// number would silently overwrite the correct one the undo just set,
  /// and nothing afterward would ever correct it (a real, reported bug: two
  /// swipes, two undos, and the header stayed one short of where it
  /// started). [_pendingSeen] alone can't catch this — it only tracks
  /// writes that haven't been *sent* yet, and this race is about one that
  /// already has.
  int _remainingSeq = 0;

  void _syncSaving() {
    final saving = _writesInFlight > 0 || _pendingSeen.isNotEmpty;
    if (saving != state.saving) state = state.copyWith(saving: saving);
  }

  @override
  ReviewQueueState build() {
    ref.onDispose(() => _batchTimer?.cancel());
    // An edit made to a transaction anywhere (the Wallet list, a sheet, this
    // deck's own card) lands on the copy the deck holds — on a card still to
    // review and on one already swiped, so Undo puts back the current one.
    listenToTransactionEdits(ref, (e) {
      final cards = applyTransactionEdit(state.cards, e.id, e.edit);
      final reviewed = applyTransactionEdit(state.reviewed, e.id, e.edit);
      if (identical(cards, state.cards) && identical(reviewed, state.reviewed))
        return;
      state = state.copyWith(cards: cards, reviewed: reviewed);
    });
    return const ReviewQueueState();
  }

  /// Loads once, off the startup path. Fired unawaited from the splash and
  /// again from Home's `initState` (a second caller joins the in-flight
  /// request), purely so `/review` opens instantly once a push or the home
  /// card is actually tapped — it never triggers navigation on its own. With
  /// review off it costs nothing.
  Future<void> warmUp() {
    if (state.loaded || !ref.read(reviewModeProvider).isOn)
      return Future.value();
    return _inFlight ??= _load().whenComplete(() => _inFlight = null);
  }

  /// A fresh first page — what the deck does on open, whichever way it was
  /// reached (a push tap, the home card, or Settings → Review now).
  Future<void> refresh() =>
      _inFlight ??= _load().whenComplete(() => _inFlight = null);

  Future<void> _load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final page = await fetchApi();
      state = state.copyWith(
        cards: page.transactions,
        remaining: page.remaining,
        newestId: page.newestId,
        nextCursor: page.nextCursor,
        loaded: true,
        isLoading: false,
        reviewed: const [],
        loadedAt: DateTime.now(),
      );
    } catch (e) {
      // Loaded stays true, like the notification feed: a queue that failed to
      // load is not worth an interruption, and the deck shows its own error.
      state = state.copyWith(
        isLoading: false,
        loaded: true,
        error: e.toString(),
      );
    }
  }

  Future<void> loadMore() async {
    final cursor = state.nextCursor;
    if (cursor == null || state.isLoadingMore) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await fetchApi(cursor: cursor);
      final have = {
        for (final t in state.cards) t.id,
        ...state.reviewed.map((t) => t.id),
      };
      state = state.copyWith(
        cards: [
          ...state.cards,
          ...page.transactions.where((t) => !have.contains(t.id)),
        ],
        nextCursor: page.nextCursor,
        isLoadingMore: false,
      );
    } catch (_) {
      // The deck still has cards; the next swipe past the threshold tries again.
      state = state.copyWith(isLoadingMore: false);
    }
  }

  /// The top card was swiped away (either direction — both mean reviewed).
  void reviewTop() {
    if (state.cards.isEmpty) return;
    final top = state.cards.first;
    state = state.copyWith(
      cards: state.cards.sublist(1),
      remaining: (state.remaining - 1).clamp(0, 1 << 30),
      reviewed: [...state.reviewed, top],
      saving: true,
    );
    ref
        .read(transactionsProvider.notifier)
        .onTransactionSeenChanged(top.id, true);
    _pendingSeen.add(top.id);
    _batchTimer?.cancel();
    if (state.cards.isEmpty) {
      // The last card: there is no run of swipes left to batch with, and the
      // screen is now waiting on the server's word, so send it straight away.
      unawaited(flush());
    } else {
      _batchTimer = Timer(batchDelay, () => unawaited(flush()));
    }
    if (state.cards.length <= kReviewPrefetchThreshold) unawaited(loadMore());
  }

  /// Puts the most recently swiped card back on top.
  Future<void> undo() async {
    if (state.reviewed.isEmpty) return;
    final last = state.reviewed.last;
    state = state.copyWith(
      cards: [last, ...state.cards],
      remaining: state.remaining + 1,
      reviewed: state.reviewed.sublist(0, state.reviewed.length - 1),
    );
    ref
        .read(transactionsProvider.notifier)
        .onTransactionSeenChanged(last.id, false);
    // Still waiting in the batch: simply don't send it.
    if (_pendingSeen.remove(last.id)) return;
    // Already sent (or being sent right now) by an earlier flush — see
    // `_remainingSeq`. This call's own response is authoritative for
    // `remaining` once it lands, *unless* something even newer (another
    // undo, another flush) has started since.
    final seq = ++_remainingSeq;
    try {
      final remaining = await seenApi([last.id], seen: false);
      if (seq == _remainingSeq) state = state.copyWith(remaining: remaining);
    } catch (_) {
      // It went through as seen and can't be taken back right now. It is still
      // on the deck, so swiping it again changes nothing server-side.
    }
  }

  /// Marks everything currently waiting seen in one call, however many pages
  /// deep the queue goes — the deck's "acknowledge all" action. Optimistic
  /// like a swipe: the deck clears at once rather than waiting on the round
  /// trip, and a failure restores exactly what was showing. Distinct from
  /// [flush]: this discards the pending batch instead of sending it (the
  /// bulk write already covers those rows) and never touches [reviewed] —
  /// Undo still means "put back the one card I actually swiped", not
  /// anything this cleared in bulk.
  Future<bool> acknowledgeAll() async {
    _batchTimer?.cancel();
    _pendingSeen.clear();
    final before = state;
    _writesInFlight++;
    state = state.copyWith(cards: const [], remaining: 0, saving: true);
    final seq = ++_remainingSeq;
    try {
      final remaining = await acknowledgeAllApi();
      if (seq == _remainingSeq) state = state.copyWith(remaining: remaining);
      // The server retires the "to review" home card; the Wallet list's own
      // cached rows (anything beyond what this session ever loaded into the
      // deck) only pick up the change on a real refetch.
      unawaited(refreshHomeCards().catchError((_) {}));
      unawaited(
        ref.read(transactionsProvider.notifier).fetch().catchError((_) {}),
      );
      return true;
    } catch (_) {
      state = before;
      return false;
    } finally {
      _writesInFlight--;
      _syncSaving();
    }
  }

  /// Sends whatever the batch holds. Called by the timer, right away on the
  /// last card, and when the deck closes.
  ///
  /// What a failure means depends on whether there is anything left to look
  /// at. Mid-deck it is retried quietly with the next batch — the user is busy
  /// with a card, and yanking earlier ones back on top of it would be worse
  /// than the delay. With the deck empty the screen is waiting on this very
  /// answer, so a failure puts the unsaved cards back and says so
  /// ([ReviewQueueState.saveFailures]) instead of letting the finish beat
  /// claim something that did not happen.
  Future<void> flush() async {
    _batchTimer?.cancel();
    if (_pendingSeen.isEmpty) return;
    final ids = _pendingSeen.toList();
    _pendingSeen.clear();
    _writesInFlight++;
    // See `_remainingSeq`: claimed *before* the request goes out, so an undo
    // of one of these very ids — which can't use `_pendingSeen` any more,
    // since these are gone from it now — bumps it and this response's
    // eventual `remaining` is recognised as stale and skipped.
    final seq = ++_remainingSeq;
    var saved = false;
    try {
      final remaining = await seenApi(ids, seen: true);
      saved = true;
      if (_pendingSeen.isEmpty && seq == _remainingSeq)
        state = state.copyWith(remaining: remaining);
      // The server retires the "to review" home card when the queue empties.
      if (remaining == 0) unawaited(refreshHomeCards().catchError((_) {}));
    } on SubscriptionRequiredException {
      // A lapsed subscription blocks the write outright — retrying would just fail again.
      // ApiService's own handling already shows the paywall as a side effect of this
      // exception, so the only thing left to do here is genuinely undo the swipe(s):
      // put the affected cards back on the deck, exactly as `undo()` does for one.
      _restoreUnsaved(ids);
    } catch (_) {
      if (state.cards.isEmpty) {
        _restoreUnsaved(ids);
        state = state.copyWith(saveFailures: state.saveFailures + 1);
      } else {
        // Put them back for the next flush rather than lose a user's swipes.
        _pendingSeen.addAll(ids);
      }
    } finally {
      _writesInFlight--;
      _syncSaving();
    }
    // The server still has things waiting that this deck holds none of — a
    // transaction synced while the user was swiping. Fetch them rather than
    // leaving an empty deck over a non-zero count. Only once this is the last
    // write outstanding: while another is in flight the count still includes
    // cards it is about to mark seen.
    if (saved &&
        _writesInFlight == 0 &&
        _pendingSeen.isEmpty &&
        state.cards.isEmpty &&
        state.remaining > 0 &&
        !state.isLoading &&
        !state.isLoadingMore) {
      unawaited(refresh());
    }
  }

  /// Puts swiped cards whose write did not go through back on the deck, in the
  /// order they were swiped.
  void _restoreUnsaved(List<String> ids) {
    final restored = state.reviewed.where((t) => ids.contains(t.id)).toList();
    if (restored.isEmpty) return;
    final txs = ref.read(transactionsProvider.notifier);
    for (final t in restored) {
      txs.onTransactionSeenChanged(t.id, false);
    }
    state = state.copyWith(
      cards: [...restored, ...state.cards],
      remaining: state.remaining + restored.length,
      reviewed: state.reviewed.where((t) => !ids.contains(t.id)).toList(),
    );
  }

  /// One transaction marked seen *or back to unseen* from outside the deck —
  /// the list's tap-and-hold, which is a toggle (there is no equivalent
  /// control anywhere else; the detail sheet has none). Sent at once (a
  /// single deliberate action, not a run of swipes). A no-op if [tx] is
  /// already in the requested state. Throws on failure so the caller can
  /// revert what it showed.
  Future<void> setSeen(Transaction tx, bool seen) async {
    if (tx.seen == seen) return;
    final txs = ref.read(transactionsProvider.notifier);
    final before = state;
    txs.onTransactionSeenChanged(tx.id, seen);
    if (seen) {
      state = state.copyWith(
        cards: state.cards.where((t) => t.id != tx.id).toList(),
        remaining: (state.remaining - 1).clamp(0, 1 << 30),
      );
    } else {
      // Back in the queue. Not spliced into the middle of a deck the user may
      // be halfway through reviewing — the next load picks it up in order.
      state = state.copyWith(remaining: state.remaining + 1, loaded: false);
    }
    try {
      final remaining = await seenApi([tx.id], seen: seen);
      state = state.copyWith(remaining: remaining);
      if (remaining == 0 || !seen)
        unawaited(refreshHomeCards().catchError((_) {}));
    } catch (_) {
      txs.onTransactionSeenChanged(tx.id, tx.seen);
      state = before;
      rethrow;
    }
  }
}

final reviewQueueProvider =
    NotifierProvider<ReviewQueueNotifier, ReviewQueueState>(
      ReviewQueueNotifier.new,
    );
