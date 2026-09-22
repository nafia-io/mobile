import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/transaction.dart';
import '../providers/accounts_provider.dart';
import '../providers/review_provider.dart';
import '../widgets/fetch_error.dart';
import '../widgets/review/review_card_deck.dart';
import '../widgets/review/review_card_content.dart';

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

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  final _deckKey = GlobalKey<ReviewCardDeckState>();
  late final ReviewQueueNotifier _queue = ref.read(reviewQueueProvider.notifier);

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!ref.read(reviewQueueProvider).isFresh(DateTime.now())) await _queue.refresh();
      if (!mounted) return;
      // Account names for the cards' meta strip; demand-driven elsewhere.
      if (ref.read(accountsProvider).isStale) unawaited(ref.read(accountsProvider.notifier).fetch());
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

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(reviewQueueProvider);
    final done = state.reviewed.length;

    final Widget body;
    if (state.cards.isEmpty && (state.isLoading || state.isLoadingMore || !state.loaded)) {
      body = const _CardSkeleton();
    } else if (state.cards.isEmpty && state.error != null && done == 0) {
      body = Center(child: FetchErrorState(onRetry: _queue.refresh));
    } else if (state.cards.isEmpty) {
      body = _CaughtUp(reviewedCount: done, onDone: _close);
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
              onClose: _close,
              onUndo: _queue.undo,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  child: KeyedSubtree(key: ValueKey(body.runtimeType), child: body),
                ),
              ),
            ),
            _Footer(
              visible: state.cards.isNotEmpty,
              onDone: () => _deckKey.currentState?.throwTop(),
            ),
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
  final VoidCallback onClose;
  final VoidCallback onUndo;

  const _Header({
    required this.remaining,
    required this.canUndo,
    required this.onClose,
    required this.onUndo,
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
                          position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(anim),
                          child: child,
                        ),
                      ),
                      child: Text(
                        remaining == 0 ? 'All caught up' : '$remaining to go',
                        key: ValueKey(remaining),
                        style: TextStyle(fontSize: 12.5, color: context.nc.textMuted),
                      ),
                    ),
                  ],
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
  final VoidCallback onDone;

  const _Footer({required this.visible, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      child: IgnorePointer(
        ignoring: !visible,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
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
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: onDone,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Looks good'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NafiaColors.brand,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Card ──────────────────────────────────────────────────────────────────────

/// One card: the transaction in full, editable in place. Holds its own copy so
/// an edit made here shows at once, exactly as the detail sheet does.
class _ReviewCard extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _ReviewCard({required this.transaction});

  @override
  ConsumerState<_ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends ConsumerState<_ReviewCard> {
  late Transaction _tx = widget.transaction;

  void _applyEdit(Transaction Function(Transaction current) edit) {
    if (mounted) setState(() => _tx = edit(_tx));
  }

  @override
  Widget build(BuildContext context) {
    // The queue's rows carry no account name; resolve it the way the Wallet
    // list does, and fall back to the strip's own placeholder until it loads.
    final accounts = ref.watch(accountsProvider.select((s) => s.accounts));
    final account = accounts.where((a) => a.id == _tx.accountExternalId).firstOrNull;
    final tx = account == null || _tx.account.isNotEmpty
        ? _tx
        : _tx.withAccount(account: account.name, itemId: account.itemId);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: context.nc.border.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: ReviewCardContent(transaction: tx, onEdit: _applyEdit),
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

class _CardSkeletonState extends State<_CardSkeleton> with SingleTickerProviderStateMixin {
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

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 0.75).animate(_pulse),
      child: Container(
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(28),
        ),
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 20),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: NafiaColors.borderLight, borderRadius: BorderRadius.circular(18)),
            ),
            const SizedBox(height: 16),
            _bar(160, 20),
            const SizedBox(height: 14),
            _bar(120, 30),
            const SizedBox(height: 28),
            _bar(double.infinity, 56),
            const SizedBox(height: 12),
            _bar(double.infinity, 112),
          ],
        ),
      ),
    );
  }
}

// ── Caught up ─────────────────────────────────────────────────────────────────

class _CaughtUp extends StatelessWidget {
  final int reviewedCount;
  final VoidCallback onDone;

  const _CaughtUp({required this.reviewedCount, required this.onDone});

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
            builder: (context, t, child) => Transform.scale(scale: t, child: child),
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: context.nc.positive.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check_rounded, size: 44, color: context.nc.positive),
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
              reviewedCount == 0
                  ? 'Nothing waiting for a look right now. New ones will show up here, inshaAllah.'
                  : 'You went through $reviewedCount ${reviewedCount == 1 ? 'transaction' : 'transactions'}. Barakallahu feek.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.4, color: context.nc.textMuted),
            ),
          ),
          const SizedBox(height: 24),
          TextButton(onPressed: onDone, child: const Text('Done')),
        ],
      ),
    );
  }
}
