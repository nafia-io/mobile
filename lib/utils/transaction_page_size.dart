import '../models/transaction_filter.dart';

/// Average rendered height (px) of one row in the wallet transaction list,
/// including the 8px bottom padding applied between cards. Approximate —
/// used only to size the initial page request, not for layout.
const kEstimatedTransactionRowHeight = 72.0;

/// How many transactions to request so the initial page fills roughly two
/// screens' worth of scrolling, clamped to [kTransactionPageSize,
/// kMaxTransactionPageSize].
int transactionPageSizeForScreenHeight(double screenHeight) {
  final target = (2 * screenHeight / kEstimatedTransactionRowHeight).ceil();
  return target.clamp(kTransactionPageSize, kMaxTransactionPageSize);
}
