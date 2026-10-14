import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data_changes.dart';

/// What each kind of change makes stale lives in `data_changes.dart` ([dataAffectedBy]). The
/// functions here are the entry points existing callers use; each reports one [DataChange].

/// Something changed the user's transaction data server-side: a rules change, a categorization
/// re-apply. [refetchTransactions] is `false` for a caller that has already patched the Wallet
/// list in place (see `transaction_edits.dart`): refetching resets it to page 0 and throws away
/// every lazily-loaded page and the scroll position, which is wrong after one row's edit.
Future<void> refreshAfterDataChange(
  Ref ref, {
  bool refetchTransactions = true,
}) => notifyDataChanged(
  ref,
  refetchTransactions
      ? DataChange.transactionsChanged
      : DataChange.transactionEdited,
);

/// The reporting currency changed: every money figure is re-denominated.
Future<void> refreshAfterCurrencyChange(Ref ref) =>
    notifyDataChanged(ref, DataChange.currencyChanged);

/// A sync run finished committing data.
Future<void> refreshAfterSync(Ref ref) =>
    notifyDataChanged(ref, DataChange.synced);

/// An account was deleted (which always purges its history).
Future<void> refreshAfterAccountDeleted(Ref ref) =>
    notifyDataChanged(ref, DataChange.accountRemoved);

/// A manual asset was added, edited, marked sold or deleted. It does not touch
/// `userAssetsProvider` itself: every mutating call on it already updates its own state from the
/// server response.
Future<void> refreshAfterAssetChanged(Ref ref) =>
    notifyDataChanged(ref, DataChange.assetChanged);

/// Hosts the sweeps so a *screen* can trigger them: Riverpod gives `Ref` and `WidgetRef` no
/// common supertype.
class DataRefreshNotifier extends Notifier<void> {
  @override
  void build() {}

  /// Reports [change]; see [dataAffectedBy] for what it refreshes.
  Future<void> notify(DataChange change) => notifyDataChanged(ref, change);

  Future<void> refresh({bool refetchTransactions = true}) =>
      refreshAfterDataChange(ref, refetchTransactions: refetchTransactions);

  Future<void> refreshForCurrencyChange() => refreshAfterCurrencyChange(ref);

  Future<void> refreshForAccountDeleted() => refreshAfterAccountDeleted(ref);

  Future<void> refreshForAssetChanged() => refreshAfterAssetChanged(ref);
}

final dataRefreshProvider = NotifierProvider<DataRefreshNotifier, void>(
  DataRefreshNotifier.new,
);
