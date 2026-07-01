class CategoryBreakdown {
  final String categoryId;
  final String categoryName;
  final double totalSpent;
  final double percentage;
  final int transactionCount;

  const CategoryBreakdown({
    required this.categoryId,
    required this.categoryName,
    required this.totalSpent,
    required this.percentage,
    required this.transactionCount,
  });

  factory CategoryBreakdown.fromJson(Map<String, dynamic> json) =>
      CategoryBreakdown(
        categoryId: json['categoryId'] as String,
        categoryName: json['categoryName'] as String,
        totalSpent: (json['totalSpent'] as num).toDouble(),
        percentage: (json['percentage'] as num).toDouble(),
        transactionCount: json['transactionCount'] as int,
      );
}

class SpendingBreakdown {
  final int year;
  final int month;
  final double totalExpenses;
  final bool hasData;
  final List<CategoryBreakdown> categories;

  const SpendingBreakdown({
    required this.year,
    required this.month,
    required this.totalExpenses,
    required this.hasData,
    required this.categories,
  });

  factory SpendingBreakdown.fromJson(Map<String, dynamic> json) =>
      SpendingBreakdown(
        year: json['year'] as int,
        month: json['month'] as int,
        totalExpenses: (json['totalExpenses'] as num).toDouble(),
        hasData: json['hasData'] as bool,
        categories: (json['categories'] as List<dynamic>)
            .map((e) => CategoryBreakdown.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
