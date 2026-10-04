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
import 'animated_sliver_list.dart' show kListItemMotion;
import 'keyboard_safe_sheet_height.dart';
import 'skeleton_text.dart';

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
          (kind) => ApiService.fetchKindCandidates(transaction.id, kind),
      loadSplitCandidates:
          loadSplitCandidates ??
          ({query, widen = false}) => ApiService.fetchKindCandidates(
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

// ── Split ─────────────────────────────────────────────────────────────────────

/// The split step: what the person's share of a purchase was, said one of two
/// ways — typed in (cash, "we split it evenly", a payment from outside the
/// linked accounts) or by connecting the credits that paid the rest back. A
/// split is exactly one of them, so choosing one clears the other, and the
/// share at the top is always the answer: typed, or the amount less what the
/// ticked credits gave.
///
/// The credits are the server's ranking of what is plausibly a part of this
/// purchase (peer payments and even shares first, soonest after the bill
/// first); when the one they mean is not there they can search by words or an
/// amount, or look further back.
class _SplitStep extends StatefulWidget {
  final Transaction transaction;
  final Future<List<Transaction>> Function({String? query, bool widen})
  loadCandidates;
  final String? Function(Transaction) accountLabel;
  final VoidCallback onBack;
  final ValueChanged<KindChoice> onDone;

  const _SplitStep({
    required this.transaction,
    required this.loadCandidates,
    required this.accountLabel,
    required this.onBack,
    required this.onDone,
  });

  @override
  State<_SplitStep> createState() => _SplitStepState();
}

class _SplitStepState extends State<_SplitStep> {
  static const _debounce = Duration(milliseconds: 350);

  late final TextEditingController _share;
  final TextEditingController _search = TextEditingController();
  Timer? _timer;

  /// The credits ticked as having paid part of it, in the order they were ticked.
  late Map<String, Transaction> _ticked;
  late final Set<String> _initialTicked;
  late final double? _initialShare;

  String _query = '';
  bool _widen = false;
  bool _touched = false;
  late Future<List<Transaction>> _candidates;

  Transaction get _tx => widget.transaction;
  double get _total => _tx.displayAmount;

  @override
  void initState() {
    super.initState();
    final tx = _tx;
    _ticked = {
      for (final p in tx.isSplit ? tx.splitPayments : const <Transaction>[])
        p.id: p,
    };
    _initialTicked = {..._ticked.keys};
    _initialShare = tx.isSplit ? tx.splitShare : null;
    // A split that has an entered share (no payments) shows it in the field.
    // (A list row knows the share but not where it came from; the candidates
    // say, once they arrive — see _learnLinked.)
    _share = TextEditingController(
      text: tx.isSplit && tx.splitShare != null ? _plain(tx.splitShare!) : '',
    );
    _candidates = _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _share.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<List<Transaction>> _load() {
    final future = widget.loadCandidates(
      query: _query.isEmpty ? null : _query,
      widen: _widen,
    );
    future.then(_learnLinked).catchError((_) {});
    return future;
  }

  /// The payments already connected to this purchase come back with the
  /// candidates (kind `splitPayment`, pointing at it). A seed that did not
  /// carry them (a list row, a review card) learns them here — unless the
  /// person has already started choosing.
  void _learnLinked(List<Transaction> rows) {
    if (!mounted || _touched || _ticked.isNotEmpty) return;
    final linked = [
      for (final t in rows)
        if (t.kind == TransactionKind.splitPayment &&
            t.counterpartExternalId == _tx.id)
          t,
    ];
    if (linked.isEmpty) return;
    setState(() {
      _ticked = {for (final t in linked) t.id: t};
      _initialTicked
        ..clear()
        ..addAll(_ticked.keys);
      _showDerivedShare();
    });
  }

  static String _plain(double v) => v.toStringAsFixed(2);

  /// The field always shows the share: what was typed, or — while credits are
  /// ticked — what is left after them. Set from code, so it never counts as
  /// the person typing (which would clear the ticks).
  void _showDerivedShare() {
    final text = _ticked.isEmpty
        ? ''
        : _plain((_total - _covered).clamp(0.0, _total).toDouble());
    _share.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  double? get _typed {
    final text = _share.text.trim().replaceAll(',', '.');
    return text.isEmpty ? null : double.tryParse(text);
  }

  double get _covered =>
      _ticked.values.fold(0.0, (sum, t) => sum + t.amount.abs());

  bool get _typedInvalid {
    if (_share.text.trim().isEmpty) return false;
    final v = _typed;
    return v == null || v < 0 || v > _total + 0.005;
  }

  /// The person's share as it currently stands, or null while nothing has been
  /// said (so no split can be saved yet).
  double? get _shareValue => _ticked.isNotEmpty
      ? (_total - _covered).clamp(0.0, _total).toDouble()
      : (_typedInvalid ? null : _typed);

  bool get _changed {
    final now = _shareValue;
    if (now == null) return false;
    if (!_tx.isSplit) return true;
    return !(_ticked.keys.toSet().length == _initialTicked.length &&
            _ticked.keys.toSet().containsAll(_initialTicked)) ||
        (_ticked.isEmpty &&
            (_initialShare == null || (now - _initialShare).abs() > 0.004));
  }

  void _setShareText(String text) {
    _touched = true;
    setState(() {
      _share.text = text;
      _share.selection = TextSelection.collapsed(offset: text.length);
      _ticked = {};
    });
  }

  void _toggle(Transaction t) {
    _touched = true;
    setState(() {
      _ticked = _ticked.containsKey(t.id)
          ? ({..._ticked}..remove(t.id))
          : {..._ticked, t.id: t};
      _showDerivedShare();
    });
  }

  void _onSearch(String text) {
    _timer?.cancel();
    _timer = Timer(_debounce, () {
      if (!mounted || text.trim() == _query) return;
      setState(() {
        _query = text.trim();
        _candidates = _load();
      });
    });
  }

  void _lookFurther() => setState(() {
    _widen = true;
    _candidates = _load();
  });

  void _save() {
    final share = _shareValue;
    if (share == null) return;
    widget.onDone(
      KindChoice.split(
        splitShare: share,
        splitPayments: _ticked.values.toList(),
      ),
    );
  }

  List<Transaction> _rows(List<Transaction> fetched) => [
    ..._ticked.values,
    ...fetched.where((t) => !_ticked.containsKey(t.id)),
  ];

  @override
  Widget build(BuildContext context) {
    final currency = _tx.isoCurrencyCode;
    final share = _shareValue;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          title: 'Split this',
          subtitle:
              '${_tx.merchantName ?? _tx.title} · '
              '${formatAmount(_total, currency)} out',
          onBack: widget.onBack,
        ),
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _shareCard(currency, share),
                const SizedBox(height: 12),
                _evenSplits(),
                const SizedBox(height: 24),
                Text(
                  'Or connect what others paid back',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                _searchField(),
                const SizedBox(height: 12),
                _candidateList(),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              key: const ValueKey('split-save'),
              onPressed: _changed ? _save : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: NafiaColors.brand,
                foregroundColor: Colors.white,
                // Disabled it is still the brand's button, just quieter — a
                // beige slab with grey text read as a broken control.
                disabledBackgroundColor: NafiaColors.brand.withValues(
                  alpha: 0.28,
                ),
                disabledForegroundColor: Colors.white.withValues(alpha: 0.9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: const Text(
                'Save split',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// One card that is the answer: "Your share" as a big editable number on the
  /// left, what was paid and what others covered on the right. Typing in it
  /// replaces any ticked credits; ticking credits fills it in.
  Widget _shareCard(String? currency, double? share) {
    final symbol = NumberFormat.simpleCurrency(
      name: (currency ?? 'USD').toUpperCase(),
    ).currencySymbol;
    final covered = _total - (share ?? _total);
    final invalid = _typedInvalid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: context.nc.surfaceAlt,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: invalid ? context.nc.negative : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your share',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.nc.textMuted,
                      ),
                    ),
                    TextField(
                      key: const ValueKey('split-share-field'),
                      controller: _share,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      onChanged: (_) {
                        _touched = true;
                        // A typed share and connected payments are two ways
                        // of saying the same thing: typing replaces the ticks.
                        setState(() {
                          if (_share.text.trim().isNotEmpty) _ticked = {};
                        });
                      },
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: context.nc.textPrimary,
                      ),
                      cursorColor: NafiaColors.brand,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.only(top: 2),
                        prefixText: symbol,
                        prefixStyle: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: context.nc.textMuted,
                        ),
                        hintText: '0.00',
                        hintStyle: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: context.nc.textMuted.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'You paid ${formatAmount(_total, currency)}',
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    covered > 0.004
                        ? 'Others covered ${formatAmount(covered, currency)}'
                        : 'Nobody else yet',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: covered > 0.004
                          ? context.nc.positive
                          : context.nc.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (invalid)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Can’t be more than ${formatAmount(_total, currency)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.nc.negative,
              ),
            ),
          ),
      ],
    );
  }

  /// "Split evenly: 2 · 3 · 4" — three equal buttons in one row, so the common
  /// cases are one tap and never wrap onto a second line.
  Widget _evenSplits() {
    return Row(
      children: [
        for (final ways in const [2, 3, 4]) ...[
          if (ways != 2) const SizedBox(width: 8),
          Expanded(
            child: _WaysButton(
              key: ValueKey('split-ways-$ways'),
              ways: ways,
              selected:
                  _ticked.isEmpty &&
                  _typed != null &&
                  ((_typed! - _total / ways).abs() < 0.006),
              onTap: () => _setShareText((_total / ways).toStringAsFixed(2)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _searchField() => TextField(
    key: const ValueKey('split-search-field'),
    controller: _search,
    onChanged: _onSearch,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: 'Search by name or amount',
      prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: _search.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                _search.clear();
                _onSearch('');
              },
            ),
    ),
  );

  Widget _candidateList() {
    return FutureBuilder<List<Transaction>>(
      future: _candidates,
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
            onRetry: () => setState(() => _candidates = _load()),
          );
        }
        final rows = _rows(snap.data!);
        final covered = _covered;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _query.isNotEmpty
                      ? 'Nothing matches “$_query”.'
                      : 'No payments on file around this purchase.',
                  style: TextStyle(fontSize: 13, color: context.nc.textMuted),
                ),
              )
            else
              _Group(
                children: [
                  for (final t in rows)
                    () {
                      final ticked = _ticked.containsKey(t.id);
                      // More than what is left of the purchase can't have been
                      // a part of it. (Unticking always can.)
                      final tooMuch =
                          !ticked && covered + t.amount.abs() > _total + 0.005;
                      return _CandidateRow(
                        transaction: t,
                        account: widget.accountLabel(t),
                        note: tooMuch ? 'More than what’s left' : null,
                        selected: ticked,
                        multi: true,
                        enabled: !tooMuch,
                        onTap: () => _toggle(t),
                      );
                    }(),
                ],
              ),
            if (!_widen && _query.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('split-look-further'),
                    onPressed: _lookFurther,
                    style: TextButton.styleFrom(
                      foregroundColor: NafiaColors.brand,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 10,
                      ),
                      minimumSize: const Size(48, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: const Text(
                      'Look further back and ahead',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One of the even-split shortcuts: an equal-width outlined button in the
/// brand colour (filled when it is what is currently entered), so it reads as
/// tappable rather than as a disabled chip.
class _WaysButton extends StatelessWidget {
  final int ways;
  final bool selected;
  final VoidCallback onTap;

  const _WaysButton({
    super.key,
    required this.ways,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Split $ways ways',
      excludeSemantics: true,
      child: Material(
        color: selected
            ? NafiaColors.brand.withValues(alpha: 0.10)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? NafiaColors.brand : context.nc.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: SizedBox(
            height: 48,
            child: Center(
              child: Text(
                '÷ $ways',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: selected ? NafiaColors.brand : context.nc.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Pieces ────────────────────────────────────────────────────────────────────

/// A step's title (and the way back, past the first), in the shape the app's
/// other scrollable sheets use.
class _Header extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onBack;

  const _Header({required this.title, required this.subtitle, this.onBack});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(onBack == null ? 24 : 12, 8, 24, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (onBack != null)
            IconButton(
              tooltip: 'Back',
              onPressed: onBack,
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: context.nc.textPrimary,
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: context.nc.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One rounded surface holding a run of rows with hairlines between them — the
/// grouped-list shape the app's settings use — instead of a stack of separately
/// bordered boxes with a gap each.
class _Group extends StatelessWidget {
  final List<Widget> children;

  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.nc.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 52,
                color: context.nc.border,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One of the four types. Tapping it is the answer (or opens the step for what
/// it is paired with, when [opensStep]); the current one is marked with a check.
class _TypeRow extends StatelessWidget {
  final TransactionKind kind;
  final bool selected;
  final bool opensStep;
  final String explanation;
  final VoidCallback onTap;

  const _TypeRow({
    required this.kind,
    required this.selected,
    required this.opensStep,
    required this.explanation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = kindPresentation(kind);
    final accent = selected ? NafiaColors.brand : context.nc.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(p.icon, size: 20, color: accent),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        explanation,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (selected)
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 20,
                    color: NafiaColors.brand,
                  ),
                if (opensStep)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: context.nc.textMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Refunded $25.00 of $40.00", with a bar — how much of what was spent has
/// come back so far, updating as credits are ticked. It fills brand-coloured
/// and, when everything has come back, green.
class _RefundTally extends StatelessWidget {
  final double refunded;
  final double total;
  final String? currency;

  const _RefundTally({
    required this.refunded,
    required this.total,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final fraction = total <= 0 ? 0.0 : (refunded / total).clamp(0.0, 1.0);
    final full = total > 0 && refunded >= total - 0.005;
    return Semantics(
      label:
          'Refunded ${formatAmount(refunded, currency)} of ${formatAmount(total, currency)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Refunded',
                style: TextStyle(fontSize: 13, color: context.nc.textMuted),
              ),
              const Spacer(),
              Text(
                '${formatAmount(refunded, currency)} of ${formatAmount(total, currency)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: full ? context.nc.positive : context.nc.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraction),
              duration: kListItemMotion,
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 6,
                backgroundColor: context.nc.border,
                color: full ? context.nc.positive : NafiaColors.brand,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  final VoidCallback onRetry;

  const _LoadError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Couldn’t load suggestions.',
              style: TextStyle(fontSize: 13, color: context.nc.textMuted),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// One candidate: a row that could be paired with, or a credit that could have
/// refunded this. Single-choice steps mark only the current one with a check
/// (tapping is the answer); the multi-choice step shows checkboxes.
class _CandidateRow extends StatelessWidget {
  final Transaction transaction;
  final String? account;

  /// A second, quieter line — "$15.00 already refunded", "More than what's left".
  final String? note;
  final bool selected;
  final bool multi;
  final bool enabled;
  final VoidCallback onTap;

  const _CandidateRow({
    required this.transaction,
    required this.account,
    required this.selected,
    required this.onTap,
    this.note,
    this.multi = false,
    this.enabled = true,
  });

  static final DateFormat _date = DateFormat('MMM d');

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final subtitle = [_date.format(t.date), ?account].join(' · ');
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  // The selection lives on the left, ticked or not, and stays there
                  // when chosen: a checkbox for several, a radio for one.
                  _Indicator(selected: selected, multi: multi),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.merchantName ?? t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.nc.textMuted,
                          ),
                        ),
                        if (note != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            note!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: enabled
                                  ? context.nc.positive
                                  : context.nc.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatSignedAmount(-t.amount, t.isoCurrencyCode),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: t.amount < 0
                          ? context.nc.positive
                          : context.nc.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The way out of a single-choice step when nothing on file fits.
class _NoneRow extends StatelessWidget {
  final String label;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  const _NoneRow({
    required this.label,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                _Indicator(selected: selected, multi: false),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hint,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The selection mark at the left of a choice row: a radio when one thing can be
/// chosen, a checkbox when several can. Always drawn — empty when unselected — so
/// the column never has a gap where the mark will go, and filled in place when
/// chosen rather than moving anywhere.
class _Indicator extends StatelessWidget {
  final bool selected;
  final bool multi;

  const _Indicator({required this.selected, required this.multi});

  @override
  Widget build(BuildContext context) {
    final icon = multi
        ? (selected
              ? Icons.check_box_rounded
              : Icons.check_box_outline_blank_rounded)
        : (selected
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_unchecked_rounded);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      child: Icon(
        icon,
        key: ValueKey(icon),
        size: 20,
        color: selected ? NafiaColors.brand : context.nc.textMuted,
      ),
    );
  }
}

/// A candidate row's shape, while the server ranks them.
class _CandidateSkeleton extends StatelessWidget {
  const _CandidateSkeleton();

  @override
  Widget build(BuildContext context) {
    const title = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
    const sub = TextStyle(fontSize: 12);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            SizedBox(width: 36),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonText(sample: 'Merchant name', style: title),
                  SizedBox(height: 2),
                  SkeletonText(sample: 'Sep 00 · Account', style: sub),
                ],
              ),
            ),
            SkeletonText(sample: r'$000.00', style: title),
          ],
        ),
      ),
    );
  }
}
