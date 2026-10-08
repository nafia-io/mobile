import 'package:flutter/material.dart';

import '../models/transaction.dart';
import '../providers/scoped_transactions_provider.dart';
import 'paged_list_slivers.dart';
import 'transaction_detail_sheet.dart';
import 'wallet_transaction_card.dart';

/// A scoped transaction list ([ScopedTransactionsState]) as slivers: [PagedListSlivers] with a
/// wallet row for each transaction, opening its detail sheet. A category's transactions use it.
class ScopedTransactionSlivers extends StatelessWidget {
  final ScopedTransactionsState state;

  /// The notifier's `finishRemoval`: a row that left (taken out of the category) has finished its exit.
  final ValueChanged<String>? onRemoved;
  final String emptySubtitle;
  final String label;
  final bool showCategory;
  final bool showKind;

  const ScopedTransactionSlivers({
    super.key,
    required this.state,
    required this.emptySubtitle,
    this.onRemoved,
    this.label = 'TRANSACTIONS',
    this.showCategory = true,
    this.showKind = true,
  });

  @override
  Widget build(BuildContext context) => PagedListSlivers<Transaction>(
    state: state,
    dateOf: (tx) => tx.date,
    keyOf: (tx) => tx.id,
    onRemoved: onRemoved == null ? null : (key) => onRemoved!(key as String),
    label: label,
    emptySubtitle: emptySubtitle,
    itemBuilder: (context, tx) => WalletTransactionCard(
      tx: tx,
      showCategory: showCategory,
      showKind: showKind,
      onTap: () => showTransactionDetail(context, tx),
    ),
  );
}
