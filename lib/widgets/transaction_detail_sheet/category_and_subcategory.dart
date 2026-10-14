part of '../transaction_detail_sheet.dart';

// ── Category and subcategory ─────────────────────────────────────────────────

class CategoryRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;
  final bool compact;

  const CategoryRow({
    required this.transaction,
    required this.onEdit,
    this.compact = false,
  });

  @override
  ConsumerState<CategoryRow> createState() => CategoryRowState();
}

class CategoryRowState extends ConsumerState<CategoryRow> {
  late String? _categoryId = widget.transaction.categoryId;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant CategoryRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The sheet's silent background refresh (`_TransactionDetailSheetState._refresh`)
    // replaces `_tx` wholesale once the real fetch lands, which is what's supposed
    // to correct a stale seed (e.g. reopening this sheet from a list — like Deen >
    // Sadaqah's own cached feed — that wasn't patched after an earlier edit made
    // elsewhere). Without this, `_categoryId` stays locked to whatever it was
    // seeded with at construction and never picks up the correction. Skipped while
    // a local edit is in flight or already committed, so it can't clobber the very
    // change the user just made in this same sheet — unless the category itself
    // moved since.
    final moved =
        oldWidget.transaction.categoryId != widget.transaction.categoryId;
    if (!_busy &&
        (!_editedLocally || moved) &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _categoryId = widget.transaction.categoryId;
    }
  }

  Future<void> _pick() async {
    if (_busy) return;
    final previous = _categoryId;
    await pickCategoryFor(
      context,
      widget.transaction,
      widget.onEdit,
      categoryId: _categoryId,
      onStart: (chosen) => setState(() {
        _categoryId = chosen.id;
        _busy = true;
        _editedLocally = true;
      }),
      onSaved: (result) {
        if (!mounted) return;
        setState(() => _categoryId = result.categoryId);
      },
      onFailed: () {
        if (!mounted) return;
        setState(() {
          _categoryId = previous;
          _editedLocally = false;
        });
      },
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesConfigProvider).categories;
    final codeNames = ref.watch(categoryNamesProvider);
    final current = _categoryId == null
        ? null
        : categories.where((c) => c.id == _categoryId).firstOrNull;

    // Never `?? widget.transaction.categoryName` bare — that's the raw,
    // never-overwritten Plaid detailed code (`bank_transactions.category`,
    // e.g. "TRANSFER_OUT_TRANSFER_OUT_FROM_APPS"), which must not reach the
    // UI. When the resolved id misses, fall through the server's raw-code →
    // display-name map first; only a genuine cold start (no `/auth/me` yet)
    // or a code this binary doesn't know still shows the raw string.
    final raw = widget.transaction.category;
    final label =
        current?.name ??
        (raw != null ? codeNames[raw] : null) ??
        widget.transaction.categoryName;

    if (widget.compact) {
      return _ChipControl(
        icon: current != null
            ? iconForSlug(current.icon)
            : Icons.category_outlined,
        color: current != null
            ? parseCategoryColor(current.color, NafiaColors.brand)
            : NafiaColors.brand,
        label: label,
        active: true,
        onTap: _pick,
        busy: _busy,
      );
    }

    return _ActionRow(
      icon: current != null
          ? iconForSlug(current.icon)
          : Icons.category_outlined,
      iconColor: current != null
          ? parseCategoryColor(current.color, NafiaColors.brand)
          : context.nc.textMuted,
      title: 'Category',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Bounded + ellipsized — the trailing slot
          // sits after an `Expanded` title with no width of its own, so an
          // unconstrained long value (a raw code, or just a long custom
          // category name) pushed the row past its edge ("RIGHT OVERFLOWED").
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.nc.textSecondary,
                height: 1.2,
              ),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          const _RowChevron(),
        ],
      ),
      onTap: _pick,
      busy: _busy,
    );
  }
}

/// The transaction's subcategory — chosen on its own, so it need not be one of
/// the category's usual ones. When it is from another category the row says so
/// ("Usually in Travel"); one a person chose says that too, and the picker can
/// hand it back to the bank.
class SubcategoryRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;

  const SubcategoryRow({
    super.key,
    required this.transaction,
    required this.onEdit,
  });

  @override
  ConsumerState<SubcategoryRow> createState() => SubcategoryRowState();
}

class SubcategoryRowState extends ConsumerState<SubcategoryRow> {
  late String? _subcategoryId = widget.transaction.subcategoryId;
  late bool _manual = widget.transaction.subcategoryManual;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant SubcategoryRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Same reconciliation as [CategoryRowState]: take a corrected seed, but not
    // over a change made here that is in flight or already committed.
    final moved =
        oldWidget.transaction.subcategoryId !=
            widget.transaction.subcategoryId ||
        oldWidget.transaction.subcategoryManual !=
            widget.transaction.subcategoryManual;
    if (!_busy &&
        (!_editedLocally || moved) &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _subcategoryId = widget.transaction.subcategoryId;
      _manual = widget.transaction.subcategoryManual;
    }
  }

  Future<void> _pick() async {
    if (_busy) return;
    final previous = (_subcategoryId, _manual);
    await pickSubcategoryFor(
      context,
      widget.transaction,
      widget.onEdit,
      subcategoryId: _subcategoryId,
      manual: _manual,
      onStart: (choice) => setState(() {
        if (choice.subcategory != null) {
          _subcategoryId = choice.subcategory!.id;
          _manual = true;
        }
        _busy = true;
        _editedLocally = true;
      }),
      onSaved: (result) {
        if (!mounted) return;
        setState(() {
          _subcategoryId = result.subcategoryId ?? _subcategoryId;
          _manual = result.subcategoryManual;
        });
      },
      onFailed: () {
        if (!mounted) return;
        setState(() {
          _subcategoryId = previous.$1;
          _manual = previous.$2;
          _editedLocally = false;
        });
      },
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(categoriesConfigProvider);
    final sub = _subcategoryId == null
        ? null
        : state.subcategories.where((s) => s.id == _subcategoryId).firstOrNull;
    final parent = sub == null
        ? null
        : state.categories.where((c) => c.id == sub.categoryId).firstOrNull;
    final elsewhere =
        parent != null &&
        widget.transaction.categoryId != null &&
        parent.id != widget.transaction.categoryId;
    final subtitle = [
      if (elsewhere) 'Usually in ${parent.name}',
      if (_manual) 'Chosen by you',
    ].join(' · ');
    return _ActionRow(
      icon: Icons.label_outline_rounded,
      iconColor: parent != null
          ? parseCategoryColor(parent.color, NafiaColors.brand)
          : context.nc.textMuted,
      title: 'Subcategory',
      subtitle: subtitle.isEmpty ? null : subtitle,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              sub?.name ?? 'Automatic',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.nc.textSecondary,
                height: 1.2,
              ),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          const _RowChevron(),
        ],
      ),
      onTap: _pick,
      busy: _busy,
    );
  }
}

/// Opens the category picker for [transaction] and files it under the category
/// the user picks. Only the category changes: its subcategory is a separate
/// choice (see [pickSubcategoryFor]). The server's answer is published on the
/// shared channel, so every copy of the transaction moves together;
/// [onStart]/[onSaved]/[onFailed] let a row show the choice at once and take it
/// back if the write fails. [categoryId] is what the caller shows now (default:
/// the transaction's own).
Future<void> pickCategoryFor(
  BuildContext context,
  Transaction transaction,
  TxEdit onEdit, {
  String? categoryId,
  void Function(Category chosen)? onStart,
  void Function(FilingResult result)? onSaved,
  VoidCallback? onFailed,
}) async {
  final current = categoryId ?? transaction.categoryId;
  final chosen = await showCategoryPickerSheet(
    context,
    selectedId: current,
    title: 'Category',
    subtitle: 'Where this money counts in your budgets and reports.',
  );
  if (chosen == null || chosen.id == current) return;
  onStart?.call(chosen);
  if (!context.mounted) return;
  await _saveFiling(
    context,
    transaction,
    onEdit,
    categoryId: chosen.id,
    failure: 'Could not update category.',
    onSaved: onSaved,
    onFailed: onFailed,
  );
}

/// Opens the subcategory picker for [transaction] — any subcategory, whichever
/// category it is usually filed under — and files it under the one picked,
/// leaving its category alone. A subcategory a person chose ([manual]) can be
/// handed back to the bank from the picker. Callbacks as for [pickCategoryFor].
Future<void> pickSubcategoryFor(
  BuildContext context,
  Transaction transaction,
  TxEdit onEdit, {
  String? subcategoryId,
  bool? manual,
  void Function(SubcategoryChoice choice)? onStart,
  void Function(FilingResult result)? onSaved,
  VoidCallback? onFailed,
}) async {
  final current = subcategoryId ?? transaction.subcategoryId;
  final isManual = manual ?? transaction.subcategoryManual;
  final choice = await showSubcategoryChoiceSheet(
    context,
    selectedId: current,
    selectedNote: isManual ? 'Chosen by you' : null,
    categoryId: transaction.categoryId,
    automaticLabel: isManual ? 'Automatic' : null,
    automaticNote: 'What your bank says',
  );
  if (choice == null) return;
  if (choice.subcategory == null
      ? !isManual
      : choice.subcategory!.id == current) {
    return;
  }
  onStart?.call(choice);
  if (!context.mounted) return;
  await _saveFiling(
    context,
    transaction,
    onEdit,
    subcategoryId: choice.subcategory?.id,
    resetSubcategory: choice.subcategory == null,
    failure: 'Could not update subcategory.',
    onSaved: onSaved,
    onFailed: onFailed,
  );
}

Future<void> _saveFiling(
  BuildContext context,
  Transaction transaction,
  TxEdit onEdit, {
  String? categoryId,
  String? subcategoryId,
  bool resetSubcategory = false,
  required String failure,
  void Function(FilingResult result)? onSaved,
  VoidCallback? onFailed,
}) async {
  final container = containerFor(context);
  try {
    final result = await CategoriesApi.setTransactionCategory(
      transaction.id,
      categoryId: categoryId,
      subcategoryId: subcategoryId,
      resetSubcategory: resetSubcategory,
    );
    // Said to the whole app the moment the write lands, so the Wallet list
    // patches this one row where it stands — no refetch, which would reset it
    // to page 0. `onEdit` falls back to the app's container once a sheet is
    // closed (see [transactionEditsFor]).
    onEdit(
      (t) => t.withFiling(
        categoryId: result.categoryId,
        subcategoryId: result.subcategoryId,
        subcategoryManual: result.subcategoryManual,
      ),
    );
    onSaved?.call(result);
    // Budgets, Home and Insights follow; the container captured above so a closed sheet can't
    // swallow it (see [applyTransactionKind]).
    container
        .read(dataRefreshProvider.notifier)
        .refresh(refetchTransactions: false)
        .catchError((_) {});
  } catch (_) {
    onFailed?.call();
    final toastContext = context.mounted
        ? context
        : goRouter.routerDelegate.navigatorKey.currentContext;
    if (toastContext != null && toastContext.mounted) {
      showTopToast(toastContext, message: failure);
    }
  }
}
