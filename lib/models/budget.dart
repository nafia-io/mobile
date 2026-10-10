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

  factory Budget.fromJson(
    Map<String, dynamic> json, {
    String? knownCategoryName,
  }) => Budget(
    id: json['id'] as String,
    userId: json['userId'] as String?,
    categoryId: json['categoryId'] as String,
    categoryName:
        (json['categoryName'] as String?) ??
        knownCategoryName ??
        (json['categoryId'] as String),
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

  /// Set for a subcategory budget, whose [categoryId] is then the category the
  /// subcategory usually belongs to. Its spend is every transaction carrying the
  /// subcategory, whichever category it is filed in.
  final String? subcategoryId;
  final String? subcategoryName;

  const BudgetWithSpending({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    required this.monthlyLimit,
    this.currency = 'USD',
    required this.spent,
    this.spentIncomplete = false,
    this.subcategoryId,
    this.subcategoryName,
  });

  bool get isSubcategory => subcategoryId != null;

  factory BudgetWithSpending.fromJson(Map<String, dynamic> json) =>
      BudgetWithSpending(
        id: json['id'] as String,
        categoryId: json['categoryId'] as String,
        categoryName: json['categoryName'] as String,
        monthlyLimit: (json['monthlyLimit'] as num).toDouble(),
        currency: json['currency'] as String? ?? 'USD',
        spent: (json['spent'] as num).toDouble(),
        spentIncomplete: json['spentIncomplete'] as bool? ?? false,
        subcategoryId: json['subcategoryId'] as String?,
        subcategoryName: json['subcategoryName'] as String?,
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

  /// Subcategory budgets, each under the category it belongs to now. One
  /// counts in the totals only when its category has no budget of its own.
  final List<BudgetWithSpending> subcategoryBudgets;

  const BudgetOverview({
    required this.totalBudgeted,
    required this.totalSpent,
    required this.budgets,
    required this.totalCount,
    this.incomplete = false,
    this.subcategoryBudgets = const [],
  });

  factory BudgetOverview.fromJson(Map<String, dynamic> json) => BudgetOverview(
    totalBudgeted: (json['totalBudgeted'] as num).toDouble(),
    totalSpent: (json['totalSpent'] as num).toDouble(),
    budgets: (json['budgets'] as List<dynamic>)
        .map((e) => BudgetWithSpending.fromJson(e as Map<String, dynamic>))
        .toList(),
    totalCount: json['totalCount'] as int,
    incomplete: json['incomplete'] as bool? ?? false,
    subcategoryBudgets: (json['subcategoryBudgets'] as List<dynamic>? ?? [])
        .map((e) => BudgetWithSpending.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  /// Built from lists held locally: totals count category budgets plus the
  /// subcategory budgets whose category has none (the rest are inside it).
  factory BudgetOverview.of(
    List<BudgetWithSpending> budgets, {
    List<BudgetWithSpending> subcategoryBudgets = const [],
  }) {
    final budgeted = budgets.map((b) => b.categoryId).toSet();
    final counted = [
      ...budgets,
      ...subcategoryBudgets.where((s) => !budgeted.contains(s.categoryId)),
    ];
    return BudgetOverview(
      totalBudgeted: counted.fold(0.0, (s, b) => s + b.monthlyLimit),
      totalSpent: counted.fold(0.0, (s, b) => s + b.spent),
      budgets: budgets,
      totalCount: counted.length,
      incomplete: counted.any((b) => b.spentIncomplete),
      subcategoryBudgets: subcategoryBudgets,
    );
  }

  static BudgetOverview empty() => const BudgetOverview(
    totalBudgeted: 0,
    totalSpent: 0,
    budgets: [],
    totalCount: 0,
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
