class Budget {
  final String id;
  final String? userId;
  final String categoryId;
  final String categoryName;
  final double monthlyLimit;

  const Budget({
    required this.id,
    this.userId,
    required this.categoryId,
    required this.categoryName,
    required this.monthlyLimit,
  });

  Budget copyWith({
    String? id,
    String? userId,
    String? categoryId,
    String? categoryName,
    double? monthlyLimit,
  }) => Budget(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    categoryId: categoryId ?? this.categoryId,
    categoryName: categoryName ?? this.categoryName,
    monthlyLimit: monthlyLimit ?? this.monthlyLimit,
  );

  factory Budget.fromJson(Map<String, dynamic> json, {String? knownCategoryName}) => Budget(
    id: json['id'] as String,
    userId: json['userId'] as String?,
    categoryId: json['categoryId'] as String,
    categoryName: (json['categoryName'] as String?)
        ?? knownCategoryName
        ?? (json['categoryId'] as String),
    monthlyLimit: (json['monthlyLimit'] as num).toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    if (userId != null) 'userId': userId,
    'categoryId': categoryId,
    'categoryName': categoryName,
    'monthlyLimit': monthlyLimit,
  };
}

class BudgetWithSpending {
  final String id;
  final String categoryId;
  final String categoryName;
  final double monthlyLimit;
  /// The currency [monthlyLimit] was typed in. `spent` is always in the reporting
  /// currency — per-row native, converted totals.
  final String currency;
  final double spent;

  /// True when [spent] is missing an amount the server couldn't convert into the
  /// reporting currency — the UI shows "—" for spent / remaining rather than an
  /// understated figure.
  final bool spentIncomplete;

  const BudgetWithSpending({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    required this.monthlyLimit,
    this.currency = 'USD',
    required this.spent,
    this.spentIncomplete = false,
  });

  factory BudgetWithSpending.fromJson(Map<String, dynamic> json) =>
      BudgetWithSpending(
        id: json['id'] as String,
        categoryId: json['categoryId'] as String,
        categoryName: json['categoryName'] as String,
        monthlyLimit: (json['monthlyLimit'] as num).toDouble(),
        currency: json['currency'] as String? ?? 'USD',
        spent: (json['spent'] as num).toDouble(),
        spentIncomplete: json['spentIncomplete'] as bool? ?? false,
      );

  Budget toBudget() => Budget(
    id: id,
    categoryId: categoryId,
    categoryName: categoryName,
    monthlyLimit: monthlyLimit,
  );
}

class BudgetOverview {
  final double totalBudgeted;
  final double totalSpent;
  final List<BudgetWithSpending> budgets;

  /// Every budget the user has for the month, regardless of how many
  /// [budgets] was truncated to (e.g. the home screen's top-N snapshot).
  final int totalCount;

  /// True when any budget's spend couldn't be fully converted into the reporting
  /// currency — [totalSpent] and the derived "left" / "over" figures are
  /// understated, so the summary card shows "—" for them.
  final bool incomplete;

  const BudgetOverview({
    required this.totalBudgeted,
    required this.totalSpent,
    required this.budgets,
    required this.totalCount,
    this.incomplete = false,
  });

  factory BudgetOverview.fromJson(Map<String, dynamic> json) => BudgetOverview(
    totalBudgeted: (json['totalBudgeted'] as num).toDouble(),
    totalSpent: (json['totalSpent'] as num).toDouble(),
    budgets: (json['budgets'] as List<dynamic>)
        .map((e) => BudgetWithSpending.fromJson(e as Map<String, dynamic>))
        .toList(),
    totalCount: json['totalCount'] as int,
    incomplete: json['incomplete'] as bool? ?? false,
  );

  static BudgetOverview empty() => const BudgetOverview(
    totalBudgeted: 0,
    totalSpent: 0,
    budgets: [],
    totalCount: 0,
  );
}

class SpendingCategory {
  final String categoryId;
  final String categoryName;
  final double totalSpent;

  /// True when [totalSpent] is missing an amount the server couldn't convert
  /// into the reporting currency.
  final bool incomplete;

  const SpendingCategory({
    required this.categoryId,
    required this.categoryName,
    required this.totalSpent,
    this.incomplete = false,
  });

  factory SpendingCategory.fromJson(Map<String, dynamic> json) =>
      SpendingCategory(
        categoryId: json['categoryId'] as String,
        categoryName: json['categoryName'] as String,
        totalSpent: (json['totalSpent'] as num).toDouble(),
        incomplete: json['incomplete'] as bool? ?? false,
      );
}

/// Combined view model: a spending category optionally paired with a budget.
class SpendingBudgetItem {
  final String categoryId;
  final String categoryName;
  final double totalSpent;
  final Budget? budget;

  const SpendingBudgetItem({
    required this.categoryId,
    required this.categoryName,
    required this.totalSpent,
    this.budget,
  });

  bool get hasBudget => budget != null;
}
