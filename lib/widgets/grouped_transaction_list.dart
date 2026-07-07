import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/transaction.dart';
import 'transaction_detail_sheet.dart';
import 'transaction_list_item.dart';

class GroupedTransactionList extends StatelessWidget {
  final List<Transaction> transactions;

  const GroupedTransactionList({super.key, required this.transactions});

  @override
  Widget build(BuildContext context) {
    // Build list with date separators
    final List<Object> items = [];
    DateTime? lastDate;
    for (final tx in transactions) {
      final txDay = DateTime(tx.date.year, tx.date.month, tx.date.day);
      if (lastDate == null || txDay != lastDate) {
        items.add(txDay);
        lastDate = txDay;
      }
      items.add(tx);
    }

    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final today = DateTime(now.year, now.month, now.day);

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        MediaQuery.of(context).padding.bottom + 16,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];

        if (item is DateTime) {
          String label;
          if (item == today) {
            label = 'Today';
          } else if (item == yesterday) {
            label = 'Yesterday';
          } else {
            final isCurrentYear = item.year == now.year;
            label = isCurrentYear
                ? DateFormat('MMMM d').format(item)
                : DateFormat('MMMM d, yyyy').format(item);
          }

          return Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 8),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: context.nc.textMuted,
                letterSpacing: 0.1,
              ),
            ),
          );
        }

        // Transaction card — group consecutive-day items into a card
        final tx = item as Transaction;

        // Determine if previous item is same date group, or if this is first of group
        final prevItem = i > 0 ? items[i - 1] : null;
        final nextItem = i < items.length - 1 ? items[i + 1] : null;
        final isFirst = prevItem is DateTime;
        final isLast = nextItem == null || nextItem is DateTime;

        return GestureDetector(
          onTap: () => showTransactionDetail(context, tx),
          child: Container(
            decoration: BoxDecoration(
              color: context.nc.surface,
              borderRadius: BorderRadius.vertical(
                top: isFirst ? const Radius.circular(16) : Radius.zero,
                bottom: isLast ? const Radius.circular(16) : Radius.zero,
              ),
              boxShadow: isFirst ? NafiaShadows.card : null,
            ),
            child: Column(
              children: [
                TransactionListItem(transaction: tx),
                if (!isLast)
                  Divider(
                    height: 1,
                    indent: 70,
                    endIndent: 0,
                    color: context.nc.borderLight,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
