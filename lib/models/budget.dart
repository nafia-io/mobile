class Budget {
  final String id;
  final String userId;
  final String categoryId;
  final String categoryName;
  final double monthlyLimit;

  const Budget({
    required this.id,
    required this.userId,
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

  factory Budget.fromJson(Map<String, dynamic> json) => Budget(
    id: json['id'] as String,
    userId: json['userId'] as String,
    categoryId: json['categoryId'] as String,
    categoryName: json['categoryName'] as String,
    monthlyLimit: (json['monthlyLimit'] as num).toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'categoryId': categoryId,
    'categoryName': categoryName,
    'monthlyLimit': monthlyLimit,
  };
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
