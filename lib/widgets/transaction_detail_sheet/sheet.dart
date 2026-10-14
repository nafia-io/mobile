part of '../transaction_detail_sheet.dart';

// ── Sheet ─────────────────────────────────────────────────────────────────────

class _TransactionDetailSheet extends ConsumerStatefulWidget {
  final Transaction seed;
  final bool markSeenOnOpen;

  const _TransactionDetailSheet({
    required this.seed,
    this.markSeenOnOpen = true,
  });

  @override
  ConsumerState<_TransactionDetailSheet> createState() =>
      _TransactionDetailSheetState();
}

class _TransactionDetailSheetState
    extends ConsumerState<_TransactionDetailSheet> {
  /// Starts as the seed and is replaced wholesale by [_refresh] on success —
  /// never gated behind a loading/error branch, because the seed alone is
  /// already a complete, correct, fully-interactive sheet. This is what
  /// makes every field's layout fixed from the first frame: nothing here
  /// ever transitions from "unknown" to "known", only (rarely, silently)
  /// from "known" to "freshly confirmed known".
  late Transaction _tx = widget.seed;

  @override
  void initState() {
    super.initState();
    // This sheet's own copy takes every edit published for its transaction —
    // its own rows', the review deck's, the Wallet list's — from the shared
    // channel, so it never has to be told about them one surface at a time.
    _editsSub = ref.read(transactionEditsProvider).stream.listen((e) {
      if (e.id == widget.seed.id && mounted) setState(() => _tx = e.edit(_tx));
    });
    _markSeenOnOpen();
    _refresh();
  }

  StreamSubscription<TransactionEditEvent>? _editsSub;

  @override
  void dispose() {
    _editsSub?.cancel();
    super.dispose();
  }

  /// Opening a transaction is seeing it. Only while review is on (otherwise
  /// seen/unseen is invisible and there is nothing to record). No API call of
  /// its own: `_refresh` below fires the transaction detail GET regardless,
  /// and the server now marks a row seen as a side effect of that same GET
  /// (see api/CLAUDE.md) — so this only has to reflect it locally, at once,
  /// in the sheet and in the Wallet list, rather than wait on a round trip.
  ///
  /// The Wallet-list patch is deferred with `Future.microtask` — **not**
  /// merely routed through `rootContainer` instead of `ref`, which was tried
  /// first and does not work: `rootContainer` (`services/root_container.dart`)
  /// is handed to the app via `UncontrolledProviderScope`, so it *is* the
  /// same container the widget tree builds against, and Riverpod's "tried to
  /// modify a provider while the widget tree was building" assertion is keyed
  /// off the container's build phase, not off which reference reached it.
  /// The only real fix — the one the assertion's own message recommends — is
  /// to run the mutation after this frame finishes, which a microtask does.
  /// `rootContainer`, not `ref`, is still right for *that* deferred call: by
  /// the time it runs the sheet may already be closed and disposed, and
  /// `ref.read` on a disposed `ConsumerState` throws `StateError` where
  /// `rootContainer.read` does not (see [applyTransactionKind]).
  /// `_tx` itself is plain local state, so setting it directly is fine.
  void _markSeenOnOpen() {
    if (!widget.markSeenOnOpen ||
        widget.seed.seen ||
        !ref.read(reviewModeProvider).isOn)
      return;
    _tx = _tx.withSeen(true);
    Future.microtask(() {
      rootContainer
          .read(transactionsProvider.notifier)
          .onTransactionSeenChanged(widget.seed.id, true);
    });
  }

  /// A row's successful edit, said once to the whole app — the Wallet list, the
  /// review deck, and this sheet's own [_tx] all take it from the shared channel
  /// (see transaction_edits.dart), so this sheet neither patches any of them nor
  /// needs to be open for the rest to hear it: the write already succeeded
  /// server-side by the time a row calls this.
  void _applyEdit(Transaction Function(Transaction current) edit) {
    transactionEditsFor(context).publish(widget.seed.id, edit);
  }

  /// A **silent** background refresh, not a loading gate. It exists for
  /// exactly two things the seed can never carry: the reporting-currency
  /// approximation (server-computed, see `_ApproxReportingAmount`) and the
  /// rare case where this row changed elsewhere since the list was last
  /// fetched. Both are genuinely optional — the sheet is already fully
  /// correct and fully usable without either — so a failure here is
  /// swallowed rather than surfaced: replacing a working, fully-interactive
  /// sheet with `FetchErrorState` because a *bonus* figure couldn't be
  /// confirmed would take away something that already works in order to
  /// complain about something that was never required.
  Future<void> _refresh() async {
    try {
      final fresh = await TransactionsApi.fetchTransaction(
        widget.seed.id,
        markSeen: widget.markSeenOnOpen,
      );
      // Seen is edited on this sheet (and set by opening it), so the local value
      // wins over a fetch that may have been answered before that write landed.
      if (mounted) setState(() => _tx = fresh.withSeen(_tx.seen));
    } catch (_) {
      // Nothing to do — see doc comment above. The seed keeps showing.
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            // Flexible + a scroll view: bounded by the safe area (see
            // `showTransactionDetail`), so a sheet taller than the screen —
            // small phone, large text, a long list of refunds — scrolls inside
            // instead of running under the status bar.
            Flexible(
              child: SingleChildScrollView(
                child: TransactionDetailContent(
                  transaction: _tx,
                  onEdit: _applyEdit,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
