import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'clock_provider.dart';
import '../models/transaction.dart';
import '../services/api_service.dart';
import 'auth_provider.dart';
import 'transactions_provider.dart';

class MonthlySummary {
  final double totalIncome;
  final double totalExpenses;
  final double netFlow; // income - expenses
  final double totalSadaqah;
  final DateTime month;
  final int transactionCount;

  /// The server couldn't convert a currency this month's totals depend on into
  /// the reporting currency, so income / expenses / netFlow / sadaqah understate
  /// reality. The UI shows `—` for those figures (and anything derived) rather
  /// than a wrong number. Always false for single-currency users and for the
  /// locally-computed fallback.
  final bool incomplete;

  MonthlySummary({
    required this.totalIncome,
    required this.totalExpenses,
    required this.netFlow,
    this.totalSadaqah = 0,
    required this.month,
    required this.transactionCount,
    this.incomplete = false,
  });

  MonthlySummary copyWith({
    double? totalIncome,
    double? totalExpenses,
    double? netFlow,
    double? totalSadaqah,
    DateTime? month,
    int? transactionCount,
    bool? incomplete,
  }) => MonthlySummary(
    totalIncome: totalIncome ?? this.totalIncome,
    totalExpenses: totalExpenses ?? this.totalExpenses,
    netFlow: netFlow ?? this.netFlow,
    totalSadaqah: totalSadaqah ?? this.totalSadaqah,
    month: month ?? this.month,
    transactionCount: transactionCount ?? this.transactionCount,
    incomplete: incomplete ?? this.incomplete,
  );

  factory MonthlySummary.fromJson(Map<String, dynamic> json) => MonthlySummary(
    totalIncome: (json['income'] as num).toDouble(),
    totalExpenses: (json['expenses'] as num).toDouble(),
    netFlow: (json['netFlow'] as num).toDouble(),
    totalSadaqah: (json['sadaqah'] as num?)?.toDouble() ?? 0,
    month: DateTime(json['year'] as int, json['month'] as int),
    transactionCount: json['transactionCount'] as int,
    incomplete: json['incomplete'] as bool? ?? false,
  );
}

class CategorySpending {
  final String category;
  final String? categoryName;
  final String? categoryIconUrl;
  final double amount;
  final int transactionCount;

  CategorySpending({
    required this.category,
    this.categoryName,
    this.categoryIconUrl,
    required this.amount,
    required this.transactionCount,
  });
}

/// Notifier for managing the selected month
class SelectedMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    // Follow the calendar across a month boundary, but only while the user is
    // still sitting on what was "this month" — a manually-picked past month is
    // left alone. Without this the picker keeps presenting last month as current
    // after midnight on the 1st while MonthPace already treats it as past.
    ref.listen(clockDayProvider, (prev, next) {
      if (prev == null) return;
      final wasThisMonth = DateTime(prev.year, prev.month, 1);
      final nowThisMonth = DateTime(next.year, next.month, 1);
      if (wasThisMonth != nowThisMonth && state == wasThisMonth) {
        state = nowThisMonth;
      }
    });
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void setMonth(DateTime month) {
    state = DateTime(month.year, month.month, 1);
  }

  void previousMonth() {
    final prev = DateTime(state.year, state.month - 1, 1);
    state = prev;
  }

  void nextMonth() {
    final now = DateTime.now();
    final nextDate = DateTime(state.year, state.month + 1, 1);
    // Don't allow selecting future months
    if (nextDate.isBefore(DateTime(now.year, now.month + 1))) {
      state = nextDate;
    }
  }
}

/// Provider for the current selected month (user can navigate to previous months)
final selectedMonthProvider = NotifierProvider<SelectedMonthNotifier, DateTime>(
  SelectedMonthNotifier.new,
);

/// Provider to get monthly summary for a specific month
final monthlySummaryProvider = Provider.family<MonthlySummary, DateTime>((
  ref,
  month,
) {
  final allTransactions = ref.watch(transactionsProvider).transactions;

  // Filter transactions for the given month
  final monthTransactions = allTransactions.where((tx) {
    return tx.date.year == month.year && tx.date.month == month.month;
  }).toList();

  // Calculate totals
  double totalIncome = 0;
  double totalExpenses = 0;

  for (final tx in monthTransactions) {
    if (tx.type == TransactionType.income) {
      // Plaid sign convention: income transactions carry a negative amount.
      totalIncome += -tx.amount;
    } else {
      totalExpenses += tx.amount;
    }
  }

  final netFlow = totalIncome - totalExpenses;

  return MonthlySummary(
    totalIncome: totalIncome,
    totalExpenses: totalExpenses,
    netFlow: netFlow,
    month: month,
    transactionCount: monthTransactions.length,
  );
});

/// Convenience provider to get summary for the currently selected month
final currentMonthlySummaryProvider = Provider<MonthlySummary>((ref) {
  final selectedMonth = ref.watch(selectedMonthProvider);
  return ref.watch(monthlySummaryProvider(selectedMonth));
});

/// Provider to get spending by category for a specific month
final spendingByCategoryProvider =
    Provider.family<List<CategorySpending>, DateTime>((ref, month) {
      final allTransactions = ref.watch(transactionsProvider).transactions;
      final names = ref.watch(categoryNamesProvider);

      // Filter transactions for the given month that are expenses
      final monthExpenses = allTransactions.where((tx) {
        return tx.date.year == month.year &&
            tx.date.month == month.month &&
            tx.type == TransactionType.expense;
      }).toList();

      // Group by category
      final categoryMap = <String, List<Transaction>>{};
      for (final tx in monthExpenses) {
        final key = tx.categoryName;
        categoryMap.putIfAbsent(key, () => []).add(tx);
      }

      // Convert to CategorySpending list and sort by amount
      final categoryList = categoryMap.entries.map((entry) {
        final txList = entry.value;
        final totalAmount = txList.fold<double>(
          0,
          (sum, tx) => sum + tx.amount,
        );
        final first = txList.first;

        return CategorySpending(
          category: entry.key,
          categoryName: names[first.categoryName] ?? first.categoryName,
          categoryIconUrl: first.categoryIconUrl,
          amount: totalAmount,
          transactionCount: txList.length,
        );
      }).toList();

      // Sort by amount descending
      categoryList.sort((a, b) => b.amount.compareTo(a.amount));

      // Move 'Uncategorized' to the end if it exists
      final uncategorizedIndex = categoryList.indexWhere(
        (c) => c.category == 'Uncategorized',
      );
      if (uncategorizedIndex != -1) {
        final uncategorized = categoryList.removeAt(uncategorizedIndex);
        categoryList.add(uncategorized);
      }

      return categoryList;
    });

/// Convenience provider to get spending by category for the currently selected month
final currentSpendingByCategoryProvider = Provider<List<CategorySpending>>((
  ref,
) {
  final selectedMonth = ref.watch(selectedMonthProvider);
  return ref.watch(spendingByCategoryProvider(selectedMonth));
});

/// Backend-sourced monthly summary. Fetches the aggregated record from the API.
/// Keyed by [DateTime] (year + month). Auto-invalidated by [SyncPollerNotifier]
/// when a sync cycle completes so the home card stays fresh.
final monthlySummaryApiProvider = FutureProvider.autoDispose
    .family<MonthlySummary, DateTime>((ref, month) async {
      return ApiService.fetchMonthlySummary(month.year, month.month);
    });

/// Convenience BE provider for the currently selected month.
/// Falls back to the locally-computed value while the network request is in flight
/// or if the request fails, so the UI never shows a blank state.
final currentMonthlyApiSummaryProvider = Provider<MonthlySummary>((ref) {
  final selectedMonth = ref.watch(selectedMonthProvider);
  final asyncApi = ref.watch(monthlySummaryApiProvider(selectedMonth));
  final local = ref.watch(currentMonthlySummaryProvider);
  return asyncApi.when(
    data: (v) => v,
    loading: () => local,
    error: (e, _) => local,
  );
});
