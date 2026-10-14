part of '../transactions_tab.dart';

// ── Filter sheet ──────────────────────────────────────────────────────────────

class _FilterSheet extends ConsumerStatefulWidget {
  final TransactionFilter initial;
  final List<Category> categories;
  final List<Account> accounts;

  const _FilterSheet({
    required this.initial,
    required this.categories,
    required this.accounts,
  });

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late String _sortBy;
  late int? _month;
  late String? _type;
  late String? _category;
  late String? _account;
  late Set<String> _tagIds;
  late String? _status;
  late String? _seen;
  late String? _sadaqah;
  late String? _note;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// What a transaction is (see `TransactionKind`), as the type filter offers
  /// it: income and expenses are the ordinary two, and transfer, refund, split
  /// (the split purchases and the payments toward them) and
  /// ignored are the other kinds — each shows exactly its own rows. Too many
  /// for one segmented row on a small phone, so they are pills.
  static const _typeOptions = [
    (null, 'All'),
    ('income', 'Income'),
    ('expense', 'Expenses'),
    ('transfer', 'Transfers'),
    ('refund', 'Refunds'),
    ('split', 'Splits'),
    ('ignored', 'Ignored'),
  ];

  /// The entire set — Plaid's `Transaction` model carries exactly one
  /// settlement signal (`pending: bool`), so "Settled"/"Pending" is not an
  /// abbreviated list, it's the whole one. See mobile/CLAUDE.md's "the
  /// pending glyph is the only status glyph" note before adding a third
  /// option here.
  static const _statusOptions = [
    (null, 'All'),
    ('settled', 'Settled'),
    ('pending', 'Pending'),
  ];

  /// Unseen *is* the review queue (see api/CLAUDE.md's "Seen / unseen and
  /// the review deck" note) — this section only shows when review mode is
  /// on, since with it off every row is seen and the filter would do nothing.
  static const _seenOptions = [
    (null, 'All'),
    ('seen', 'Seen'),
    ('unseen', 'Unseen'),
  ];

  static const _sadaqahOptions = [
    (null, 'All'),
    ('sadaqah', 'Sadaqah'),
    ('not_sadaqah', 'Not sadaqah'),
  ];

  static const _noteOptions = [
    (null, 'All'),
    ('with_note', 'With note'),
    ('without_note', 'Without note'),
  ];

  @override
  void initState() {
    super.initState();
    _sortBy = widget.initial.sortBy;
    _month = widget.initial.month;
    _type = widget.initial.type;
    _status = widget.initial.status;
    _seen = widget.initial.seen;
    _sadaqah = widget.initial.sadaqah;
    _note = widget.initial.note;
    _category = widget.initial.category;
    // Drop a stale account selection (e.g. the account was unlinked) so it
    // can't linger invisibly in the applied filter.
    final initialAccount = widget.initial.accountId;
    _account = widget.accounts.any((a) => a.id == initialAccount)
        ? initialAccount
        : null;
    _tagIds = {...widget.initial.tagIds};
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: context.nc.textSecondary,
        letterSpacing: 0.4,
      ),
    ),
  );

  Widget _sortButton(String value, String label) {
    final active = _sortBy == value;
    return GestureDetector(
      onTap: () => setState(() => _sortBy = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active ? NafiaColors.brand : context.nc.muted,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : context.nc.textMuted,
          ),
        ),
      ),
    );
  }

  /// The 3-option "All / X / Y" segmented control TRANSACTION TYPE and
  /// STATUS both use — factored out once a second section needed the exact
  /// same shape, rather than a second copy-pasted `Row`.
  Widget _segmentedRow(
    List<(String?, String)> options,
    String? value,
    ValueChanged<String?> onChanged,
  ) {
    return Row(
      children: options.map((o) {
        final active = value == o.$1;
        final isLast = o == options.last;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: isLast ? 0 : 8),
            child: GestureDetector(
              onTap: () => onChanged(o.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: glassSurfaceDecoration(
                  context,
                  radius: 12,
                  base: active ? NafiaColors.brand : context.nc.muted,
                ),
                child: Text(
                  o.$2,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: active ? Colors.white : context.nc.textMuted,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _pill(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8, bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: glassSurfaceDecoration(
          context,
          radius: 20,
          base: active ? NafiaColors.brand : context.nc.muted,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : context.nc.textMuted,
          ),
        ),
      ),
    );
  }

  /// "Checking ••1234" — the mask disambiguates two same-named accounts.
  static String _accountLabel(Account a) {
    final mask = a.mask;
    final hasMask = mask.isNotEmpty && mask != '????';
    return hasMask ? '${a.name} ••$mask' : a.name;
  }

  @override
  Widget build(BuildContext context) {
    final allTags = ref.watch(tagsProvider).tags;
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.70),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.muted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Filter Transactions',
                style: GoogleFonts.fraunces(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
          ),
          Divider(height: 1, color: context.nc.border),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('SORT BY'),
                  Row(
                    children: [
                      Expanded(child: _sortButton('newest', 'Newest First')),
                      const SizedBox(width: 10),
                      Expanded(child: _sortButton('oldest', 'Oldest First')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _sortButton('highest', 'Highest Amount')),
                      const SizedBox(width: 10),
                      Expanded(child: _sortButton('lowest', 'Lowest Amount')),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle('MONTH'),
                  Wrap(
                    children: [
                      _pill(
                        'All',
                        _month == null,
                        () => setState(() => _month = null),
                      ),
                      for (var i = 0; i < _months.length; i++)
                        _pill(
                          _months[i],
                          _month == i + 1,
                          () => setState(
                            () => _month = (_month == i + 1) ? null : i + 1,
                          ),
                        ),
                    ],
                  ),
                  if (widget.categories.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('CATEGORY'),
                    Wrap(
                      children: [
                        _pill(
                          'All',
                          _category == null,
                          () => setState(() => _category = null),
                        ),
                        for (final cat in widget.categories)
                          _pill(
                            cat.name,
                            _category == cat.id,
                            () => setState(
                              () => _category = (_category == cat.id)
                                  ? null
                                  : cat.id,
                            ),
                          ),
                      ],
                    ),
                  ],
                  // Tags are multi-select and narrow with ALL semantics: each
                  // one you add removes rows rather than adding them, which is
                  // why they read as a stack rather than a single choice.
                  if (allTags.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('TAGS'),
                    Wrap(
                      children: [
                        _pill(
                          'Any',
                          _tagIds.isEmpty,
                          () => setState(_tagIds.clear),
                        ),
                        for (final tag in allTags)
                          _pill(
                            tag.name,
                            _tagIds.contains(tag.id),
                            () => setState(() {
                              _tagIds.contains(tag.id)
                                  ? _tagIds.remove(tag.id)
                                  : _tagIds.add(tag.id);
                            }),
                          ),
                      ],
                    ),
                    if (_tagIds.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Showing transactions with all ${_tagIds.length} tags',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.nc.textSecondary,
                          ),
                        ),
                      ),
                  ],
                  // Only worth filtering by account when there's more than
                  // one — a single-account filter is identical to "All".
                  if (widget.accounts.length > 1) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('ACCOUNT'),
                    Wrap(
                      children: [
                        _pill(
                          'All',
                          _account == null,
                          () => setState(() => _account = null),
                        ),
                        for (final acc in widget.accounts)
                          _pill(
                            _accountLabel(acc),
                            _account == acc.id,
                            () => setState(
                              () => _account = (_account == acc.id)
                                  ? null
                                  : acc.id,
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  _sectionTitle('TRANSACTION TYPE'),
                  Wrap(
                    children: [
                      for (final o in _typeOptions)
                        _pill(
                          o.$2,
                          _type == o.$1,
                          () => setState(() => _type = o.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle('STATUS'),
                  _segmentedRow(
                    _statusOptions,
                    _status,
                    (v) => setState(() => _status = v),
                  ),
                  // Filtering by seen/unseen only means something once review
                  // mode is on — with it off every row is seen, so the section
                  // is hidden rather than offered as a no-op.
                  if (ref.watch(reviewModeProvider).isOn) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('SEEN'),
                    _segmentedRow(
                      _seenOptions,
                      _seen,
                      (v) => setState(() => _seen = v),
                    ),
                  ],
                  const SizedBox(height: 20),
                  _sectionTitle('SADAQAH'),
                  _segmentedRow(
                    _sadaqahOptions,
                    _sadaqah,
                    (v) => setState(() => _sadaqah = v),
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle('NOTE'),
                  _segmentedRow(
                    _noteOptions,
                    _note,
                    (v) => setState(() => _note = v),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: context.nc.border),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + bottomPadding),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () =>
                        Navigator.of(context).pop(const TransactionFilter()),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: context.nc.border,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(
                      TransactionFilter(
                        sortBy: _sortBy,
                        month: _month,
                        type: _type,
                        status: _status,
                        seen: ref.read(reviewModeProvider).isOn ? _seen : null,
                        sadaqah: _sadaqah,
                        note: _note,
                        category: _category,
                        accountId: _account,
                        tagIds: _tagIds.toList(),
                      ),
                    ),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: NafiaColors.brand,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'Apply',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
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

// ── Helpers ───────────────────────────────────────────────────────────────────

/// Converts a Plaid PRIMARY category key to a human-readable label.
/// e.g. "FOOD_AND_DRINK" → "Food & Drink"
String formatPrimaryCategory(String key) {
  const connectors = {'AND': '&', 'AND_NON': '& Non'};
  return key
      .split('_')
      .map((w) => connectors[w] ?? (w[0] + w.substring(1).toLowerCase()))
      .join(' ');
}
