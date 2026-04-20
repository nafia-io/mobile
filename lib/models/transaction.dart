enum TransactionType { income, expense }

class Transaction {
  final String id;
  final String itemId;
  final String title;
  final double amount;
  final DateTime date;
  final String category;
  final String? categoryName;
  final String? categoryIconUrl;
  final TransactionType type;
  final String account;

  Transaction({
    required this.id,
    required this.itemId,
    required this.title,
    required this.amount,
    required this.date,
    required this.category,
    this.categoryName,
    this.categoryIconUrl,
    required this.type,
    required this.account,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) {
    final isExpense = ((json['amount'] as num?) ?? 0) > 0;
    return Transaction(
      id: json['transactionId'] as String? ?? '',
      itemId: json['accountId'] as String? ?? '',
      title: json['name'] as String? ?? 'Unknown',
      amount: ((json['amount'] as num?) ?? 0).abs().toDouble(),
      date:
          DateTime.tryParse(
            json['datetime']?.toString() ?? json['date']?.toString() ?? '',
          ) ??
          DateTime.now(),
      category:
          (json['category'] as List?)?.firstOrNull?.toString() ??
          'Uncategorized',
      categoryName: json['categoryName'] as String?,
      categoryIconUrl: json['categoryIconUrl'] as String?,
      type: isExpense ? TransactionType.expense : TransactionType.income,
      account: json['accountId'] as String? ?? '',
    );
  }
}
