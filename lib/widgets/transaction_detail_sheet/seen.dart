part of '../transaction_detail_sheet.dart';

// ── Seen ─────────────────────────────────────────────────────────────────────

/// Tags on this transaction — many, unlike the single Category row above it.
///
/// Editing here only ever writes the user's **manual** tags; anything a rule
/// applied stays server-side and is not removable from this row, which is why
/// the chips are read-only and the whole row opens the picker instead.
class TagsRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;
  final bool compact;

  const TagsRow({
    required this.transaction,
    required this.onEdit,
    this.compact = false,
  });

  @override
  ConsumerState<TagsRow> createState() => TagsRowState();
}

class TagsRowState extends ConsumerState<TagsRow> {
  // Seeded synchronously from the already-fetched transaction — no separate
  // `GET .../tags` round trip on open. `widget.transaction` here is the
  // *resolved* detail-endpoint fetch (see `_TransactionDetailSheetState`'s
  // `_future`), and that endpoint now carries `tagIds` inline, exactly for
  // this: a page whose data we already have has nothing left to load.
  late List<String> _tagIds = widget.transaction.tagIds;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant TagsRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // See CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _tagIds = widget.transaction.tagIds;
    }
  }

  /// Called by the picker sheet on every toggle (debounced) — persists to the
  /// server, reflects success into this row, and patches the Wallet list.
  /// Rethrows on failure so the picker's own optimistic state can roll back
  /// and tell the user, right where they're looking; this row is behind the
  /// still-open sheet either way; nothing here needs its own busy indicator.
  Future<void> _saveTags(Set<String> tagIds) async {
    final saved = await TagsApi.setTransactionTags(
      widget.transaction.id,
      tagIds.toList(),
    );
    // This row's own reflected state needs a live widget; the Wallet-list
    // patch below does not, and must not be skipped just because the sheet
    // closed while the save was in flight (previously a bare `if (!mounted)
    // return` dropped both together — see [applyTransactionKind] for
    // why `ref` itself can't be used once this row is disposed).
    if (mounted) {
      setState(() {
        _tagIds = saved;
        _editedLocally = true;
      });
    }
    // No full refetch (unlike a category change): tags are off the money path,
    // so nothing a server-side re-apply would recompute. The Wallet list, the
    // review deck and any open sheet take it from the shared edit channel.
    widget.onEdit((t) => t.withTags(saved));
  }

  Future<void> _edit() => showTagPickerSheet(
    context,
    selected: _tagIds.toSet(),
    onChanged: _saveTags,
  );

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(tagsProvider);
    final resolved = all.resolve(_tagIds);

    if (widget.compact) {
      return _ChipControl(
        icon: Icons.sell_outlined,
        color: NafiaColors.brand,
        label: resolved.isEmpty
            ? 'Tags'
            : resolved.length == 1
            ? resolved.first.name
            : '${resolved.length} tags',
        active: true,
        onTap: _edit,
      );
    }

    return _ActionRow(
      icon: Icons.sell_outlined,
      iconColor: NafiaColors.brand,
      title: 'Tags',
      onTap: _edit,
      trailing: _TagsSummary(tags: resolved),
    );
  }
}

/// A compact, single-line summary of a transaction's tags for the detail
/// sheet's Tags row: up to two chips, then a "+N" pill, then a chevron. A row
/// of six full chips wrapped onto three lines, which is what a plain Wrap did.
class _TagsSummary extends StatelessWidget {
  final List<Tag> tags;
  const _TagsSummary({required this.tags});

  static const _maxChips = 1;

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Add',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.nc.textSecondary,
              height: 1.2,
            ),
          ),
          const SizedBox(width: 4),
          const _RowChevron(),
        ],
      );
    }

    final shown = tags.take(_maxChips).toList();
    final extra = tags.length - shown.length;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final t in shown) ...[TagChip(tag: t), const SizedBox(width: 6)],
        if (extra > 0) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: context.nc.muted,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '+$extra',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: context.nc.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        const _RowChevron(),
      ],
    );
  }
}
