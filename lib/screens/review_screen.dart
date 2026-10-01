import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/transaction.dart';
import '../providers/accounts_provider.dart';
import '../providers/review_provider.dart';
import '../providers/transaction_edits.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/fetch_error.dart';
import '../widgets/review/review_card_deck.dart';
import '../widgets/review/review_card_content.dart';
import '../widgets/top_toast.dart';

/// The review deck: new transactions, one card at a time, with quick edits
/// (category, tags, sadaqah, exclude) right on the card. Swipe either way when
/// you're done with one.
///
/// Reached two ways, both this same route: tapping the push notification, or
/// tapping the "to review" home card — never on the app's own initiative.
/// Opening the app (cold start or coming back to it) never pops this up by
/// itself; the home card is always the passive way to know something is
/// waiting. It always shows the server's queue as of now — it refetches on
/// open unless the last warm-up landed moments ago.
///
/// Leaving early is fine and loses nothing: swipes already made are flushed,
/// the rest stay in the queue, and the home card stays up until it is empty.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

/// The key [AnimatedSwitcher] gives the deck's slot (`ValueKey(body.runtimeType)`).
const _deckSlotKey = ValueKey<Type>(ReviewCardDeck);

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  final _deckKey = GlobalKey<ReviewCardDeckState>();
  late final ReviewQueueNotifier _queue = ref.read(
    reviewQueueProvider.notifier,
  );

  /// Set the first time this screen sees something actually waiting, and
  /// never cleared — it's what tells the empty state apart from a genuine
  /// completion. Arriving to an already-empty queue and swiping/acknowledging
  /// your way to one are both "`cards.isEmpty`", but only the second is
  /// something to celebrate and auto-close over.
  bool _hadWork = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!ref.read(reviewQueueProvider).isFresh(DateTime.now()))
        await _queue.refresh();
      if (!mounted) return;
      // Account names for the cards' meta strip; demand-driven elsewhere.
      if (ref.read(accountsProvider).isStale)
        unawaited(ref.read(accountsProvider.notifier).fetch());
    });
  }

  @override
  void dispose() {
    unawaited(_queue.flush());
    super.dispose();
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      // Opened cold from a push: there is nothing underneath to go back to.
      context.go('/home');
    }
  }

  Future<void> _acknowledgeAll() async {
    final remaining = ref.read(reviewQueueProvider).remaining;
    if (remaining == 0) return;
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Mark all as reviewed?',
      body:
          "You'll skip reviewing the remaining $remaining "
          "${remaining == 1 ? 'transaction' : 'transactions'}. You can still fix any of "
          'them later from Wallet.',
      confirmLabel: 'Mark all reviewed',
    );
    if (confirmed != true || !mounted) return;
    HapticFeedback.mediumImpact();
    final ok = await _queue.acknowledgeAll();
    if (!ok && mounted) {
      showTopToast(
        context,
        message: "Couldn't mark everything reviewed. Try again.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(reviewQueueProvider);
    // A write that failed after the deck emptied puts its cards back; the
    // deck reappearing is not explanation enough.
    ref.listen<int>(reviewQueueProvider.select((s) => s.saveFailures), (
      previous,
      next,
    ) {
      if (next > (previous ?? 0)) {
        showTopToast(
          context,
          message: "Couldn't save your review. Swipe those cards again.",
        );
      }
    });
    final done = state.reviewed.length;
    if (state.cards.isNotEmpty || state.remaining > 0) _hadWork = true;
    final justFinished =
        _hadWork && state.cards.isEmpty && state.remaining == 0;

    final Widget body;
    if (state.cards.isEmpty &&
        (state.isLoading || state.isLoadingMore || !state.loaded)) {
      body = const _CardSkeleton();
    } else if (state.cards.isEmpty &&
        state.error != null &&
        (done == 0 || state.remaining > 0)) {
      // Nothing to show, and either nothing was ever loaded or the server says
      // more is waiting that we failed to fetch — not a finished queue.
      body = Center(child: FetchErrorState(onRetry: _queue.refresh));
    } else if (state.cards.isEmpty) {
      body = justFinished
          ? _JustFinished(
              reviewedCount: done,
              settled: !state.saving,
              onDone: _close,
            )
          : _CaughtUp(onDone: _close);
    } else {
      body = ReviewCardDeck(
        key: _deckKey,
        cards: state.cards,
        onReviewed: (_) => _queue.reviewTop(),
        cardBuilder: (context, tx, isTop) => _ReviewCard(transaction: tx),
      );
    }

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              remaining: state.remaining,
              canUndo: state.canUndo,
              canAcknowledgeAll: state.remaining > 0,
              onClose: _close,
              onUndo: _queue.undo,
              onAcknowledgeAll: _acknowledgeAll,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  // A deck that is leaving is hidden at once, not faded. The
                  // switcher keeps the outgoing widget as it last built — and
                  // by then its last card has been thrown off and its offset
                  // reset to centre, so fading it out puts the card you just
                  // swiped back in the middle of the screen for 280ms.
                  transitionBuilder: (child, animation) {
                    if (child.key != _deckSlotKey) {
                      return FadeTransition(opacity: animation, child: child);
                    }
                    return AnimatedBuilder(
                      animation: animation,
                      builder: (context, _) =>
                          animation.status == AnimationStatus.reverse
                          ? const SizedBox.shrink()
                          : FadeTransition(opacity: animation, child: child),
                    );
                  },
                  child: KeyedSubtree(
                    key: ValueKey(body.runtimeType),
                    child: body,
                  ),
                ),
              ),
            ),
            _Footer(visible: state.cards.isNotEmpty),
          ],
        ),
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final int remaining;
  final bool canUndo;
  final bool canAcknowledgeAll;
  final VoidCallback onClose;
  final VoidCallback onUndo;
  final VoidCallback onAcknowledgeAll;

  const _Header({
    required this.remaining,
    required this.canUndo,
    required this.canAcknowledgeAll,
    required this.onClose,
    required this.onUndo,
    required this.onAcknowledgeAll,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: Icon(Icons.close_rounded, color: context.nc.textPrimary),
              ),
              // An invisible clone of one of the two right-side icons — the
              // same ghost-widget trick the amount row's mirrored approx
              // clone uses elsewhere in this app. Without it, one icon on
              // the left against two on the right (Acknowledge all, Undo)
              // makes the Expanded title column center on the wrong
              // midpoint, visibly drifting the title toward the Close side.
              IgnorePointer(
                child: ExcludeSemantics(
                  child: Opacity(
                    opacity: 0,
                    child: IconButton(
                      onPressed: null,
                      icon: Icon(
                        Icons.playlist_add_check_rounded,
                        color: context.nc.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      'Review',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // Rolls rather than snaps, so each swipe visibly counts down.
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, 0.4),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      ),
                      child: Text(
                        remaining == 0 ? 'All caught up' : '$remaining to go',
                        key: ValueKey(remaining),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedOpacity(
                opacity: canAcknowledgeAll ? 1 : 0.35,
                duration: const Duration(milliseconds: 200),
                child: IconButton(
                  tooltip: 'Mark all as reviewed',
                  onPressed: canAcknowledgeAll ? onAcknowledgeAll : null,
                  icon: Icon(
                    Icons.playlist_add_check_rounded,
                    color: context.nc.textPrimary,
                  ),
                ),
              ),
              AnimatedOpacity(
                opacity: canUndo ? 1 : 0.35,
                duration: const Duration(milliseconds: 200),
                child: IconButton(
                  tooltip: 'Undo',
                  onPressed: canUndo ? onUndo : null,
                  icon: Icon(Icons.undo_rounded, color: context.nc.textPrimary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Footer ────────────────────────────────────────────────────────────────────

class _Footer extends StatelessWidget {
  final bool visible;

  const _Footer({required this.visible});

  @override
  Widget build(BuildContext context) {
    // No button any more — swiping (or the deck's own semantics action) is
    // the only way to move on, so this is just the hint, sitting as close to
    // the bottom as the surrounding SafeArea allows rather than leaving the
    // gap a 52dp button used to fill.
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.swipe_rounded, size: 15, color: context.nc.textMuted),
            const SizedBox(width: 6),
            Text(
              'Swipe either way when you’re done with it',
              style: TextStyle(fontSize: 12.5, color: context.nc.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Card ──────────────────────────────────────────────────────────────────────

/// One card: the transaction in full, editable in place. It holds no copy of
/// its own — an edit made here is published on the shared channel
/// (`providers/transaction_edits.dart`), which is also how the deck (and the
/// Wallet list, and any open sheet) update, so the card simply shows whatever
/// the deck now holds. The same is true in reverse: a change made anywhere else
/// reaches this card the same way.
class _ReviewCard extends ConsumerWidget {
  final Transaction transaction;

  const _ReviewCard({required this.transaction});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The queue's rows carry no account name; resolve it the way the Wallet
    // list does, and fall back to the strip's own placeholder until it loads.
    final accounts = ref.watch(accountsProvider.select((s) => s.accounts));
    final account = accounts
        .where((a) => a.id == transaction.accountExternalId)
        .firstOrNull;
    final tx = account == null || transaction.account.isNotEmpty
        ? transaction
        : transaction.withAccount(
            account: account.name,
            itemId: account.itemId,
          );

    // No white/bordered box here any more — ReviewCardContent paints the
    // whole card itself (its gradient hero band, then its own surface
    // colour underneath), so this is just the shadow + the clip that rounds
    // both bands into one card shape.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: ReviewCardContent(
          transaction: tx,
          onEdit: (edit) =>
              transactionEditsFor(context).publish(transaction.id, edit),
        ),
      ),
    );
  }
}

/// Holds the card's exact footprint while the first page loads.
class _CardSkeleton extends StatefulWidget {
  const _CardSkeleton();

  @override
  State<_CardSkeleton> createState() => _CardSkeletonState();
}

class _CardSkeletonState extends State<_CardSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Widget _bar(double width, double height) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: NafiaColors.borderLight,
      borderRadius: BorderRadius.circular(height / 2),
    ),
  );

  Widget _pill(double width) => Container(
    width: width,
    height: 34,
    decoration: BoxDecoration(
      color: NafiaColors.borderLight,
      borderRadius: BorderRadius.circular(100),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Mirrors ReviewCardContent's own shape so the swap from skeleton to
    // real content doesn't jump the layout the eye already settled on: a
    // centred hero filling the remaining space, then a row of pill-shaped
    // placeholders where the real chips will sit.
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 0.75).animate(_pulse),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: ColoredBox(
          color: context.nc.surface,
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: NafiaColors.borderLight,
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _bar(140, 15),
                      const SizedBox(height: 10),
                      _bar(120, 34),
                      const SizedBox(height: 10),
                      _bar(90, 12),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [_pill(84), _pill(70), _pill(96), _pill(88)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Caught up ─────────────────────────────────────────────────────────────────

/// Arriving to find nothing waiting — not a completion, just an empty deck.
/// No auto-dismiss: the user didn't just finish anything this session, so
/// there's nothing to rush them past.
class _CaughtUp extends StatelessWidget {
  final VoidCallback onDone;

  const _CaughtUp({required this.onDone});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 560),
            curve: Curves.easeOutBack,
            builder: (context, t, child) =>
                Transform.scale(scale: t, child: child),
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: context.nc.positive.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_rounded,
                size: 44,
                color: context.nc.positive,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'All caught up',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              'Nothing waiting for a look right now. New ones will show up here, inshaAllah.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: context.nc.textMuted,
              ),
            ),
          ),
          const SizedBox(height: 24),
          TextButton(onPressed: onDone, child: const Text('Done')),
        ],
      ),
    );
  }
}

/// The queue just emptied *during this visit* — by swiping through every
/// card, or by "Mark all as reviewed" — and that is worth a beat, not a
/// button. A checkmark lands, the copy fades in beside it, and the whole
/// thing fades itself out and calls [onDone] on its own — nothing to tap,
/// nothing to read past. If the state changes out from under it first (an
/// Undo brings a card back before the beat finishes), [AnimatedSwitcher] in
/// the parent disposes this widget along with its controller, which quietly
/// drops the pending completion — there is no explicit guard for that here
/// because none is needed.
///
/// The beat is optimistic — it starts the instant the deck empties — but it
/// does not *finish* on that: it holds just short of the fade-out until
/// [settled] says the server has the swipes. A failed write then puts the
/// cards back (and the parent swaps this away) instead of the screen having
/// already closed over it, and a slow network leaves the checkmark up rather
/// than a blank screen.
class _JustFinished extends StatefulWidget {
  final int reviewedCount;
  final bool settled;
  final VoidCallback onDone;

  const _JustFinished({
    required this.reviewedCount,
    required this.settled,
    required this.onDone,
  });

  @override
  State<_JustFinished> createState() => _JustFinishedState();
}

class _JustFinishedState extends State<_JustFinished>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 1100);

  /// Where the exit fade begins (see [_exit]) — the furthest the beat runs
  /// before the write is confirmed.
  static const _holdAt = 0.75;

  late final AnimationController _controller =
      AnimationController(vsync: this, duration: _duration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) widget.onDone();
        });

  late final Animation<double> _scale = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.0, 0.32, curve: Curves.easeOutBack),
  );
  late final Animation<double> _textIn = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.12, 0.4, curve: Curves.easeOut),
  );
  late final Animation<double> _exit = CurvedAnimation(
    parent: _controller,
    curve: const Interval(_holdAt, 1.0, curve: Curves.easeIn),
  );

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
    _controller.animateTo(widget.settled ? 1 : _holdAt);
  }

  @override
  void didUpdateWidget(_JustFinished old) {
    super.didUpdateWidget(old);
    if (widget.settled && !old.settled) _controller.animateTo(1);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) =>
          Opacity(opacity: 1 - _exit.value, child: child),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: _scale,
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: context.nc.positive.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 44,
                  color: context.nc.positive,
                ),
              ),
            ),
            const SizedBox(height: 20),
            FadeTransition(
              opacity: _textIn,
              child: Text(
                'All caught up',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            FadeTransition(
              opacity: _textIn,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  // reviewedCount is 0 when the deck emptied via "Mark all as
                  // reviewed" rather than swiping — nothing was individually
                  // gone through, so the swipe-count copy would read oddly.
                  widget.reviewedCount == 0
                      ? 'Marked everything as reviewed.'
                      : 'You went through ${widget.reviewedCount} '
                            '${widget.reviewedCount == 1 ? 'transaction' : 'transactions'}. Barakallahu feek.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: context.nc.textMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
