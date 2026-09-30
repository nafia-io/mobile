import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/transaction.dart';
import '../models/account.dart';
import '../providers/accounts_provider.dart';
import '../services/api_service.dart';
import '../utils/currency_format.dart';
import 'animated_sliver_list.dart' show kListItemMotion;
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

  const KindChoice(this.kind, [this.counterpart])
    : applyKind = true,
      linkRefunds = const [],
      unlinkRefunds = const [];

  const KindChoice.withRefunds(
    this.kind,
    this.counterpart, {
    required this.applyKind,
    this.linkRefunds = const [],
    this.unlinkRefunds = const [],
  });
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
    ),
  );
}

enum _Step { root, transfer, refundOf, refundedBy }

class _TransactionKindSheet extends ConsumerStatefulWidget {
  final Transaction transaction;
  final Future<List<Transaction>> Function(TransactionKind kind) loadCandidates;

  const _TransactionKindSheet({
    required this.transaction,
    required this.loadCandidates,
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
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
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
  };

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
                    opensStep: o.kind.isPair,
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
