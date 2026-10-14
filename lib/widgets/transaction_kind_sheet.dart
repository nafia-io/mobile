import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/transaction.dart';
import '../models/account.dart';
import '../providers/accounts_provider.dart';
import '../services/api_service.dart';
import '../utils/currency_format.dart';
import 'amount_input.dart';
import 'animated_sliver_list.dart' show kListItemMotion;
import 'keyboard_safe_sheet_height.dart';
import 'skeleton_text.dart';

part 'transaction_kind_sheet/split.dart';
part 'transaction_kind_sheet/pieces.dart';

/// A person's answer to "what is this transaction?" — its [kind], and what it
/// is paired with ([counterpart]: a transfer's other half, or the purchase a
/// refund gives back; null for none).
class KindChoice {
  final TransactionKind kind;
  final Transaction? counterpart;

  /// Whether [kind] (and [counterpart]) is to be saved on the transaction at
  /// all. False when the person only changed which credits refunded a purchase:
  /// the purchase itself is left exactly as it was, not re-decided as "Normal".
  final bool applyKind;

  /// Credits to record as refunds of this (outgoing) transaction, and refunds
  /// of it to let go of — each is its own row's reclassification, saved one by
  /// one (see `applyKindChoice`). Only a purchase has any.
  final List<Transaction> linkRefunds;
  final List<Transaction> unlinkRefunds;

  /// For [TransactionKind.split] only: the person's share of the purchase.
  /// With [splitPayments] it is what is left after them (worked out here so
  /// the row can show it before the server answers); without, it is the amount
  /// they entered and what is sent.
  final double? splitShare;

  /// For a split: the credits connected as having paid back the rest. Empty
  /// when the person entered their share instead — a split is one or the other.
  final List<Transaction> splitPayments;

  const KindChoice(this.kind, [this.counterpart])
    : applyKind = true,
      linkRefunds = const [],
      unlinkRefunds = const [],
      splitShare = null,
      splitPayments = const [];

  const KindChoice.withRefunds(
    this.kind,
    this.counterpart, {
    required this.applyKind,
    this.linkRefunds = const [],
    this.unlinkRefunds = const [],
  }) : splitShare = null,
       splitPayments = const [];

  /// A split, by [share] (entered) or by [payments] (connected).
  const KindChoice.split({
    required double this.splitShare,
    this.splitPayments = const [],
  }) : kind = TransactionKind.split,
       counterpart = null,
       applyKind = true,
       linkRefunds = const [],
       unlinkRefunds = const [];
}

/// [kindPresentation] for a transaction as it actually stands: a purchase that
/// has been refunded is still "Normal" to the totals, but it is not what the
/// person would call normal any more — it has money coming back — so it reads
/// as **Refunded**. (The kind itself is unchanged; this is only its name.)
({IconData icon, String label, String explanation}) kindPresentationOf(
  Transaction transaction,
) => transaction.kind == TransactionKind.normal && transaction.isRefunded
    ? (
        icon: Icons.assignment_return_outlined,
        label: 'Refunded',
        explanation: 'Money came back for this',
      )
    : kindPresentation(transaction.kind);

/// The icon, colour-free label and one-line explanation of each kind — shared
/// by this sheet, the detail sheet's Type row and the review card so the three
/// can never describe the same kind differently.
({IconData icon, String label, String explanation}) kindPresentation(
  TransactionKind kind,
) => switch (kind) {
  TransactionKind.normal => (
    icon: Icons.receipt_long_outlined,
    label: 'Normal',
    explanation: 'Counted as income or spending',
  ),
  TransactionKind.transfer => (
    icon: Icons.swap_horiz_rounded,
    label: 'Transfer',
    explanation: 'Between your own accounts — left out of income and spending',
  ),
  TransactionKind.refund => (
    icon: Icons.assignment_return_outlined,
    label: 'Refund',
    explanation: 'Money back for a purchase — comes off your spending',
  ),
  TransactionKind.ignored => (
    icon: Icons.visibility_off_outlined,
    label: 'Ignored',
    explanation: 'Left out of income and spending altogether',
  ),
  TransactionKind.sadaqah => (
    icon: Icons.volunteer_activism_outlined,
    label: 'Sadaqah',
    explanation: 'Given as charity, not spending',
  ),
  TransactionKind.split => (
    icon: Icons.call_split_rounded,
    label: 'Split',
    explanation: 'Others paid part — only your share counts as spending',
  ),
  TransactionKind.splitPayment => (
    icon: Icons.group_outlined,
    label: 'Split payment',
    explanation: 'Someone paying their part back — not income',
  ),
};

/// Asks what [transaction] is. Resolves to the choice, or **null when
/// dismissed or when nothing changes** — the same abandon rule every committing
/// sheet in the app follows.
///
/// A short flow, and nothing to "save": the four types are one grouped list, and
/// **tapping one is the answer** — Normal and Ignored apply at once, Transfer and
/// Refund open a second step for what it is paired with, where tapping the
/// pairing is the answer. The one place a button appears is the step that picks
/// *several* things (the credits that refunded a purchase), because one tap
/// cannot say "these three".
///
/// Pairings are ranked by the server (see `TransactionPairMatcher.suggest`):
/// equal-and-opposite rows on the user's other accounts for a transfer, earlier
/// purchases — the same merchant first — for a refund coming in, and the credits
/// that could have refunded it for a purchase going out. "None of these" is
/// always there for the single-choice steps: a transfer to an unlinked account,
/// or a refund of something older than the linked history, has nothing on file
/// to pair with and is still what it is. [loadCandidates] is a seam for tests;
/// it defaults to the API.
Future<KindChoice?> showTransactionKindSheet(
  BuildContext context,
  Transaction transaction, {
  Future<List<Transaction>> Function(TransactionKind kind)? loadCandidates,
  Future<List<Transaction>> Function({String? query, bool widen})?
  loadSplitCandidates,
}) {
  return showModalBottomSheet<KindChoice>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _TransactionKindSheet(
      transaction: transaction,
      loadCandidates:
          loadCandidates ??
          (kind) => TransactionsApi.fetchKindCandidates(transaction.id, kind),
      loadSplitCandidates:
          loadSplitCandidates ??
          ({query, widen = false}) => TransactionsApi.fetchKindCandidates(
            transaction.id,
            TransactionKind.split,
            query: query,
            widen: widen,
          ),
    ),
  );
}

enum _Step { root, transfer, refundOf, refundedBy, split }

class _TransactionKindSheet extends ConsumerStatefulWidget {
  final Transaction transaction;
  final Future<List<Transaction>> Function(TransactionKind kind) loadCandidates;
  final Future<List<Transaction>> Function({String? query, bool widen})
  loadSplitCandidates;

  const _TransactionKindSheet({
    required this.transaction,
    required this.loadCandidates,
    required this.loadSplitCandidates,
  });

  @override
  ConsumerState<_TransactionKindSheet> createState() =>
      _TransactionKindSheetState();
}

class _TransactionKindSheetState extends ConsumerState<_TransactionKindSheet> {
  _Step _step = _Step.root;
  bool _forward = true;

  Transaction get _tx => widget.transaction;

  /// Money that went out can have been refunded, and money that came in can be
  /// a refund; both ends of the pair are "Refund" as far as the person is
  /// concerned. (Only the credit is the refund to the totals — the purchase stays
  /// spending, which is what the credit nets out — but that is accounting, not
  /// something to make them pick between.)
  bool get _isOutgoing => _tx.amount > 0;
  bool get _isRefundedPurchase =>
      _tx.kind == TransactionKind.normal && _tx.isRefunded;

  /// Candidates per step, fetched the first time the step opens.
  final Map<_Step, Future<List<Transaction>>> _candidates = {};

  Future<List<Transaction>> _load(_Step step, TransactionKind kind) =>
      _candidates[step] = widget.loadCandidates(kind);

  void _go(_Step step) {
    setState(() {
      _forward = step != _Step.root;
      _step = step;
    });
  }

  void _open(TransactionKind kind) {
    switch (kind) {
      case TransactionKind.transfer:
        _candidates[_Step.transfer] ??= widget.loadCandidates(kind);
        _go(_Step.transfer);
      case TransactionKind.refund:
        final step = _isOutgoing ? _Step.refundedBy : _Step.refundOf;
        _candidates[step] ??= widget.loadCandidates(kind);
        if (step == _Step.refundedBy) _learnLinkedRefunds();
        _go(step);
      case TransactionKind.split:
        _go(_Step.split);
      case _:
        break;
    }
  }

  // ── Normal, Ignored: the tap is the answer ─────────────────────────────────

  Future<void> _chooseNormal() async {
    if (_isRefundedPurchase) {
      // No longer refunded: let go of every credit that was, and leave the
      // purchase's own kind alone.
      final linked = await _linkedRefunds();
      if (!mounted) return;
      Navigator.pop(
        context,
        linked.isEmpty
            ? null
            : KindChoice.withRefunds(
                TransactionKind.normal,
                null,
                applyKind: false,
                unlinkRefunds: linked,
              ),
      );
      return;
    }
    // Already normal: nothing to change.
    Navigator.pop(
      context,
      _tx.kind == TransactionKind.normal
          ? null
          : const KindChoice(TransactionKind.normal),
    );
  }

  void _chooseSadaqah() {
    // Already sadaqah by a person: nothing to change. Sadaqah by a rule or the
    // category: tapping it makes it the person's own answer.
    Navigator.pop(
      context,
      _tx.kind == TransactionKind.sadaqah && _tx.kindManual
          ? null
          : const KindChoice(TransactionKind.sadaqah),
    );
  }

  void _chooseIgnored() {
    // Already ignored by a person: nothing to change. Ignored by a rule or the
    // category: tapping it makes it the person's own answer.
    Navigator.pop(
      context,
      _tx.kind == TransactionKind.ignored && _tx.kindManual
          ? null
          : const KindChoice(TransactionKind.ignored),
    );
  }

  /// A credit already counted as someone's share of a split: the row only says
  /// so (it is made through the purchase), and choosing it changes nothing.
  void _keepSplitPayment() => Navigator.pop(context);

  // ── Transfer, and a credit's refund: one pairing, the tap is the answer ────

  void _choosePairing(TransactionKind kind, Transaction? counterpart) {
    final unchanged =
        _tx.kind == kind &&
        _tx.kindManual &&
        _tx.counterpartExternalId == counterpart?.id;
    Navigator.pop(context, unchanged ? null : KindChoice(kind, counterpart));
  }

  // ── A purchase's refunds: several credits, so a Done button ────────────────

  late Set<String> _initialRefunds = {for (final r in _tx.refunds) r.id};
  late Set<String> _refundIds = {..._initialRefunds};
  bool _refundsTouched = false;

  /// A list seed knows *how much* came back but not by which rows; the
  /// candidates say which of them already point at this purchase.
  void _learnLinkedRefunds() {
    _candidates[_Step.refundedBy]!.then((rows) {
      final linked = {
        for (final t in rows)
          if (t.kind == TransactionKind.refund &&
              t.counterpartExternalId == _tx.id)
            t.id,
      };
      if (mounted && !_refundsTouched && linked.isNotEmpty) {
        setState(() {
          _initialRefunds = {..._initialRefunds, ...linked};
          _refundIds = {..._initialRefunds};
        });
      }
    }).ignore();
  }

  /// Every credit refunding this purchase, as rows to let go of.
  Future<List<Transaction>> _linkedRefunds() async {
    if (_tx.refunds.isNotEmpty) return _tx.refunds;
    try {
      final rows = await widget.loadCandidates(TransactionKind.refund);
      return [
        for (final t in rows)
          if (t.kind == TransactionKind.refund &&
              t.counterpartExternalId == _tx.id)
            t,
      ];
    } catch (_) {
      return const [];
    }
  }

  bool get _refundsChanged =>
      _refundIds.length != _initialRefunds.length ||
      !_refundIds.containsAll(_initialRefunds);

  Future<void> _saveRefunds() async {
    final known = <String, Transaction>{
      for (final r in _tx.refunds) r.id: r,
      for (final r
          in await (_candidates[_Step.refundedBy] ??
                  Future.value(<Transaction>[]))
              .catchError((_) => <Transaction>[]))
        r.id: r,
    };
    if (!mounted) return;
    Navigator.pop(
      context,
      KindChoice.withRefunds(
        _tx.kind,
        null,
        applyKind: false,
        linkRefunds: [
          for (final id in _refundIds.difference(_initialRefunds)) ?known[id],
        ],
        unlinkRefunds: [
          for (final id in _initialRefunds.difference(_refundIds)) ?known[id],
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      // Keyboard-safe: the split step has a field to type in.
      child: KeyboardSafeSheetHeight(
        fraction: 0.8,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: AnimatedSize(
                duration: kListItemMotion,
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: kListItemMotion,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: Offset(_forward ? 0.06 : -0.06, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topCenter,
                    children: [...previous, ?current],
                  ),
                  child: KeyedSubtree(key: ValueKey(_step), child: _stepBody()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepBody() => switch (_step) {
    _Step.root => _rootStep(),
    _Step.transfer => _pairingStep(
      step: _Step.transfer,
      kind: TransactionKind.transfer,
      title: 'Which is the other half?',
      noneLabel: 'None of these',
      noneHint: 'It went to an account I haven’t linked',
      emptyText: 'No matching amount on your other accounts.',
    ),
    _Step.refundOf => _pairingStep(
      step: _Step.refundOf,
      kind: TransactionKind.refund,
      title: 'What was refunded?',
      noneLabel: 'None of these',
      noneHint: 'Something older than my linked history',
      emptyText: 'No earlier purchase this could refund.',
    ),
    _Step.refundedBy => _refundedByStep(),
    _Step.split => _splitStep(),
  };

  Widget _splitStep() {
    // Read here, in build, and handed down: the step builds on its own element.
    final accounts = ref.watch(accountsProvider.select((s) => s.accounts));
    return _SplitStep(
      transaction: _tx,
      loadCandidates: widget.loadSplitCandidates,
      accountLabel: (t) => _accountLabel(accounts, t),
      onBack: () => _go(_Step.root),
      onDone: (choice) => Navigator.pop(context, choice),
    );
  }

  // ── Step 1: the four types, one group ──────────────────────────────────────

  Widget _rootStep() {
    final tx = _tx;
    final current = _isRefundedPurchase ? TransactionKind.refund : tx.kind;
    final options = <({TransactionKind kind, VoidCallback onTap})>[
      (kind: TransactionKind.normal, onTap: _chooseNormal),
      // Sadaqah is giving: money that went out. Offered for a credit only when a
      // person already marked it so (a returned donation), so they can undo it.
      if (_isOutgoing || tx.kind == TransactionKind.sadaqah)
        (kind: TransactionKind.sadaqah, onTap: _chooseSadaqah),
      (
        kind: TransactionKind.transfer,
        onTap: () => _open(TransactionKind.transfer),
      ),
      (
        kind: TransactionKind.refund,
        onTap: () => _open(TransactionKind.refund),
      ),
      // Splitting is for a purchase: money that went out. A purchase that has
      // been refunded is one or the other for now — it counts net of the
      // refund, and a split counts net of the payments.
      if (_isOutgoing && !_isRefundedPurchase)
        (
          kind: TransactionKind.split,
          onTap: () => _open(TransactionKind.split),
        ),
      // A credit already counted as part of a split says so (and is changed to
      // anything else by picking that); it is never *made* one from here.
      if (tx.kind == TransactionKind.splitPayment)
        (kind: TransactionKind.splitPayment, onTap: _keepSplitPayment),
      (kind: TransactionKind.ignored, onTap: _chooseIgnored),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          title: 'What is this?',
          subtitle:
              '${tx.merchantName ?? tx.title} · '
              '${formatAmount(tx.displayAmount, tx.isoCurrencyCode)} '
              '${tx.amount < 0 ? 'in' : 'out'}',
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: _Group(
              children: [
                for (final o in options)
                  _TypeRow(
                    kind: o.kind,
                    selected: current == o.kind,
                    // A row that opens a second step says so.
                    opensStep:
                        o.kind == TransactionKind.transfer ||
                        o.kind == TransactionKind.refund ||
                        o.kind == TransactionKind.split,
                    explanation: _explain(o.kind),
                    onTap: o.onTap,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// A refund row says which end of it this is, since it is the same word for
  /// both.
  String _explain(TransactionKind kind) {
    if (kind == TransactionKind.split &&
        _tx.isSplit &&
        _tx.splitShare != null) {
      return 'Your share is ${formatAmount(_tx.splitShare!, _tx.isoCurrencyCode)} '
          'of ${formatAmount(_tx.displayAmount, _tx.isoCurrencyCode)}';
    }
    if (kind != TransactionKind.refund)
      return kindPresentation(kind).explanation;
    if (!_isOutgoing) return kindPresentation(kind).explanation;
    return _tx.isRefunded
        ? '${formatAmount(_tx.refundedAmount, _tx.isoCurrencyCode)} of '
              '${formatAmount(_tx.displayAmount, _tx.isoCurrencyCode)} came back'
        : 'Some or all of this came back';
  }

  // ── Step 2 (single choice): a transfer's other half, or what a credit refunds ─

  Widget _pairingStep({
    required _Step step,
    required TransactionKind kind,
    required String title,
    required String noneLabel,
    required String noneHint,
    required String emptyText,
  }) {
    final accounts = ref.watch(accountsProvider.select((s) => s.accounts));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          title: title,
          subtitle:
              '${_tx.merchantName ?? _tx.title} · '
              '${formatAmount(_tx.displayAmount, _tx.isoCurrencyCode)} '
              '${_tx.amount < 0 ? 'in' : 'out'}',
          onBack: () => _go(_Step.root),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: FutureBuilder<List<Transaction>>(
              future: _candidates[step],
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const _Group(
                    children: [
                      _CandidateSkeleton(),
                      _CandidateSkeleton(),
                      _CandidateSkeleton(),
                    ],
                  );
                }
                if (snap.hasError) {
                  return _LoadError(
                    onRetry: () => setState(() => _load(step, kind)),
                  );
                }
                // The row it is paired with now comes first, whether or not the
                // server still ranks it — a person reopening this must see what
                // they are changing away from.
                final currentId = _tx.kind == kind
                    ? _tx.counterpartExternalId
                    : null;
                final rows = [
                  ?(_tx.kind == kind ? _tx.counterpart : null),
                  ...snap.data!.where(
                    (t) =>
                        t.id != (_tx.kind == kind ? _tx.counterpart?.id : null),
                  ),
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          emptyText,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.nc.textMuted,
                          ),
                        ),
                      ),
                    _Group(
                      children: [
                        for (final t in rows)
                          _CandidateRow(
                            transaction: t,
                            account: _accountLabel(accounts, t),
                            note: _alreadyRefundedNote(t, kind),
                            selected: t.id == currentId,
                            onTap: () => _choosePairing(kind, t),
                          ),
                        _NoneRow(
                          label: noneLabel,
                          hint: noneHint,
                          selected:
                              _tx.kind == kind &&
                              _tx.counterpartExternalId == null,
                          onTap: () => _choosePairing(kind, null),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// "$15.00 already refunded" on a purchase a credit could be a further part
  /// of — the credit's own existing link left out of it.
  String? _alreadyRefundedNote(Transaction purchase, TransactionKind kind) {
    if (kind != TransactionKind.refund || purchase.refundedAmount <= 0) {
      return null;
    }
    final own = _tx.counterpartExternalId == purchase.id ? _tx.amount.abs() : 0;
    final others = (purchase.refundedAmount - own).clamp(0, double.infinity);
    if (others < 0.005) return null;
    return '${formatAmount(others.toDouble(), purchase.isoCurrencyCode)} already refunded';
  }

  // ── Step 2 (several choices): the credits that refunded a purchase ─────────

  Widget _refundedByStep() {
    final accounts = ref.watch(accountsProvider.select((s) => s.accounts));
    final total = _tx.amount.abs();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          title: 'What refunded this?',
          subtitle: 'Tick every credit that came back for it',
          onBack: () => _go(_Step.root),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            child: FutureBuilder<List<Transaction>>(
              future: _candidates[_Step.refundedBy],
              builder: (context, snap) {
                final rows = snap.connectionState != ConnectionState.done
                    ? null
                    : snap.hasError
                    ? null
                    : [
                        ..._tx.refunds,
                        ...snap.data!.where(
                          (t) => !_tx.refunds.any((r) => r.id == t.id),
                        ),
                      ];
                final byId = {
                  for (final t in rows ?? const <Transaction>[]) t.id: t,
                };
                final refunded = _refundIds.fold<double>(
                  0,
                  (sum, id) => sum + (byId[id]?.amount.abs() ?? 0),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RefundTally(
                      refunded: rows == null && _tx.isRefunded
                          ? _tx.refundedAmount
                          : refunded,
                      total: total,
                      currency: _tx.isoCurrencyCode,
                    ),
                    const SizedBox(height: 16),
                    if (snap.connectionState != ConnectionState.done)
                      const _Group(
                        children: [
                          _CandidateSkeleton(),
                          _CandidateSkeleton(),
                          _CandidateSkeleton(),
                        ],
                      )
                    else if (snap.hasError)
                      _LoadError(
                        onRetry: () => setState(() {
                          _load(_Step.refundedBy, TransactionKind.refund);
                          _learnLinkedRefunds();
                        }),
                      )
                    else if (rows!.isEmpty)
                      Text(
                        'Nothing on file could have refunded this.',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.nc.textMuted,
                        ),
                      )
                    else
                      _Group(
                        children: [
                          for (final t in rows)
                            _refundCreditRow(t, accounts, refunded, total),
                        ],
                      ),
                    const SizedBox(height: 16),
                  ],
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: ElevatedButton(
            onPressed: _refundsChanged ? _saveRefunds : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: NafiaColors.brand,
              foregroundColor: Colors.white,
              disabledBackgroundColor: context.nc.muted,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
            child: const Text(
              'Done',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  Widget _refundCreditRow(
    Transaction t,
    List<Account> accounts,
    double refunded,
    double total,
  ) {
    final ticked = _refundIds.contains(t.id);
    // A credit that would take the refunds past what was spent can't be ticked
    // — a purchase can't give back more than it cost. (Unticking always can.)
    final tooMuch = !ticked && refunded + t.amount.abs() > total + 0.005;
    return _CandidateRow(
      transaction: t,
      account: _accountLabel(accounts, t),
      note: tooMuch ? 'More than what’s left' : null,
      selected: ticked,
      multi: true,
      enabled: !tooMuch,
      onTap: () => setState(() {
        _refundsTouched = true;
        _refundIds = ticked
            ? ({..._refundIds}..remove(t.id))
            : {..._refundIds, t.id};
      }),
    );
  }

  String? _accountLabel(List<Account> accounts, Transaction t) {
    final a = accounts.where((a) => a.id == t.accountExternalId).firstOrNull;
    if (a == null) return null;
    return a.mask.isNotEmpty ? '${a.name} ••${a.mask}' : a.name;
  }
}
