part of '../transaction_kind_sheet.dart';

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
                    AmountInput(
                      style: AmountInputStyle.inline,
                      fieldKey: const ValueKey('split-share-field'),
                      controller: _share,
                      currencyCode: currency ?? 'USD',
                      hint: '0.00',
                      fontSize: 28,
                      accent: NafiaColors.brand,
                      onChanged: (_) {
                        _touched = true;
                        // A typed share and connected payments are two ways
                        // of saying the same thing: typing replaces the ticks.
                        setState(() {
                          if (_share.text.trim().isNotEmpty) _ticked = {};
                        });
                      },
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
