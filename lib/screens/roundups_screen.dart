import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';

class RoundUpsScreen extends StatelessWidget {
  const RoundUpsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NafiaColors.scaffold,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          color: NafiaColors.textPrimary,
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'Round Ups',
          style: TextStyle(
            color: NafiaColors.textPrimary,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF059669), Color(0xFF0D9488)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Round Ups',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.0,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Track spare change accumulated from selected accounts and settle it on your chosen schedule.',
                  style: TextStyle(color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: const [
              Expanded(
                child: _MetricCard(label: 'Accumulated', value: '\$18.42'),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _MetricCard(label: 'Next charge', value: 'Apr 28'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const _MetricCard(
            label: 'Selected accounts',
            value: '2 linked accounts',
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: NafiaGradients.brand,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(15),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Round up setup will be added next.'),
                      ),
                    );
                  },
                  child: const Center(
                    child: Text(
                      'Set Up Round Ups',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'History',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          const _RoundUpHistoryCard(
            merchant: 'Coffee House',
            spent: '\$4.37',
            roundup: '\$0.63',
            date: 'Apr 20',
          ),
          const SizedBox(height: 10),
          const _RoundUpHistoryCard(
            merchant: 'Grocery Market',
            spent: '\$28.14',
            roundup: '\$0.86',
            date: 'Apr 19',
          ),
          const SizedBox(height: 10),
          const _RoundUpHistoryCard(
            merchant: 'Fuel Station',
            spent: '\$46.72',
            roundup: '\$0.28',
            date: 'Apr 18',
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;

  const _MetricCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: NafiaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: NafiaColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundUpHistoryCard extends StatelessWidget {
  final String merchant;
  final String spent;
  final String roundup;
  final String date;

  const _RoundUpHistoryCard({
    required this.merchant,
    required this.spent,
    required this.roundup,
    required this.date,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NafiaColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFD1FAE5),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.currency_exchange_rounded,
              color: Color(0xFF047857),
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  merchant,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$spent purchase · $date',
                  style: const TextStyle(
                    fontSize: 11,
                    color: NafiaColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '+$roundup',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: Color(0xFF047857),
            ),
          ),
        ],
      ),
    );
  }
}
