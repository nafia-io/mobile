class CategoryInfo {
  final String id;
  final String name;

  const CategoryInfo({required this.id, required this.name});

  factory CategoryInfo.fromJson(Map<String, dynamic> json) => CategoryInfo(
    id: json['id'] as String,
    name: json['name'] as String,
  );
}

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
  final double spent;

  const BudgetWithSpending({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    required this.monthlyLimit,
    required this.spent,
  });

  factory BudgetWithSpending.fromJson(Map<String, dynamic> json) =>
      BudgetWithSpending(
        id: json['id'] as String,
        categoryId: json['categoryId'] as String,
        categoryName: json['categoryName'] as String,
        monthlyLimit: (json['monthlyLimit'] as num).toDouble(),
        spent: (json['spent'] as num).toDouble(),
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

  const BudgetOverview({
    required this.totalBudgeted,
    required this.totalSpent,
    required this.budgets,
    required this.totalCount,
  });

  factory BudgetOverview.fromJson(Map<String, dynamic> json) => BudgetOverview(
    totalBudgeted: (json['totalBudgeted'] as num).toDouble(),
    totalSpent: (json['totalSpent'] as num).toDouble(),
    budgets: (json['budgets'] as List<dynamic>)
        .map((e) => BudgetWithSpending.fromJson(e as Map<String, dynamic>))
        .toList(),
    totalCount: json['totalCount'] as int,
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

  const SpendingCategory({
    required this.categoryId,
    required this.categoryName,
    required this.totalSpent,
  });

  factory SpendingCategory.fromJson(Map<String, dynamic> json) =>
      SpendingCategory(
        categoryId: json['categoryId'] as String,
        categoryName: json['categoryName'] as String,
        totalSpent: (json['totalSpent'] as num).toDouble(),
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
