import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/budget.dart';
import '../../models/transaction.dart';
import '../../models/transaction_filter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/accounts_provider.dart';

class TransactionsTab extends ConsumerStatefulWidget {
  final AccountsState accountsState;
  final TransactionsState txState;
  final Future<void> Function() onRefresh;

  const TransactionsTab({
    super.key,
    required this.accountsState,
    required this.txState,
    required this.onRefresh,
  });

  @override
  ConsumerState<TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends ConsumerState<TransactionsTab> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openFilterSheet() async {
    final notifier = ref.read(transactionsProvider.notifier);
    final current = widget.txState.filter;
    final categories = ref.read(categoriesProvider);
    final result = await showModalBottomSheet<TransactionFilter>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      enableDrag: false,
      builder: (_) =>
          _FilterSheet(initial: current, categories: categories),
    );
    if (result != null) notifier.applyFilter(result);
  }

  @override
  Widget build(BuildContext context) {
    final txState = widget.txState;
    final accounts = widget.accountsState.accounts;
    final filter = txState.filter;
    final activeCount = filter.activeCount;

    return Column(
      children: [
        if (accounts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 44,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: NafiaColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: NafiaShadows.card,
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        const Icon(
                          Icons.search_rounded,
                          color: NafiaColors.textMuted,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (v) => ref
                                .read(transactionsProvider.notifier)
                                .onSearchChanged(v),
                            style: const TextStyle(
                              fontSize: 14,
                              color: NafiaColors.textPrimary,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Search transactions...',
                              hintStyle: TextStyle(
                                fontSize: 14,
                                color: NafiaColors.textMuted,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                              isDense: true,
                            ),
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _searchController,
                          builder: (_, value, __) => value.text.isNotEmpty
                              ? GestureDetector(
                                  onTap: () {
                                    _searchController.clear();
                                    ref
                                        .read(transactionsProvider.notifier)
                                        .onSearchChanged('');
                                  },
                                  child: const Padding(
                                    padding:
                                        EdgeInsets.symmetric(horizontal: 10),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: NafiaColors.textMuted,
                                    ),
                                  ),
                                )
                              : const SizedBox(width: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: _openFilterSheet,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: activeCount > 0
                              ? NafiaColors.brand
                              : NafiaColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: NafiaShadows.card,
                        ),
                        child: Icon(
                          Icons.tune_rounded,
                          color: activeCount > 0
                              ? Colors.white
                              : NafiaColors.textSecondary,
                          size: 20,
                        ),
                      ),
                      if (activeCount > 0)
                        Positioned(
                          top: -4,
                          right: -4,
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: const BoxDecoration(
                              color: NafiaColors.gold,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '$activeCount',
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: txState.isLoading && txState.transactions.isEmpty
              ? const _TransactionSkeletonList()
              : accounts.isEmpty
                  ? CustomScrollView(
                      slivers: const [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: _NoAccountsPlaceholder(),
                        ),
                      ],
                    )
                  : RefreshIndicator(
                      color: NafiaColors.brand,
                      onRefresh: widget.onRefresh,
                      child: txState.transactions.isEmpty
                          ? CustomScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              slivers: [
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Center(
                                    child: txState.syncingItemIds.isNotEmpty
                                        ? const Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              CircularProgressIndicator(
                                                  color: NafiaColors.brand),
                                              SizedBox(height: 16),
                                              Text(
                                                'Fetching your transactions…',
                                                style: TextStyle(
                                                    color: NafiaColors
                                                        .textSecondary,
                                                    fontSize: 14),
                                              ),
                                            ],
                                          )
                                        : Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 64,
                                                height: 64,
                                                decoration: const BoxDecoration(
                                                  color: NafiaColors.muted,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.receipt_long_outlined,
                                                  size: 28,
                                                  color: NafiaColors.textMuted,
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              Text(
                                                'No transactions found',
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                  color: NafiaColors.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'Try adjusting your filters\nor search query',
                                                textAlign: TextAlign.center,
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 13,
                                                  color: NafiaColors.textMuted,
                                                  height: 1.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ],
                            )
                          : NotificationListener<ScrollNotification>(
                              onNotification: (n) {
                                if (n is ScrollEndNotification &&
                                    n.metrics.pixels >=
                                        n.metrics.maxScrollExtent - 200) {
                                  ref
                                      .read(transactionsProvider.notifier)
                                      .loadMore();
                                }
                                return false;
                              },
                              child: _GroupedTransactionList(
                                transactions: txState.transactions,
                                onRefresh: widget.onRefresh,
                                isLoadingMore: txState.isLoadingMore,
                              ),
                            ),
                    ),
        ),
      ],
    );
  }
}

// ── Grouped transaction list ──────────────────────────────────────────────────

class _GroupedTransactionList extends ConsumerWidget {
  final List<Transaction> transactions;
  final Future<void> Function() onRefresh;
  final bool isLoadingMore;

  const _GroupedTransactionList({
    required this.transactions,
    required this.onRefresh,
    required this.isLoadingMore,
  });

  static Color _categoryColor(String category) {
    const palette = [
      Color(0xFF4F46E5), Color(0xFF059669), Color(0xFF3B82F6),
      Color(0xFFF59E0B), Color(0xFF7C3AED), Color(0xFFEC4899),
      Color(0xFF0891B2), Color(0xFF65A30D),
    ];
    return palette[category.hashCode.abs() % palette.length];
  }

  static IconData _categoryIcon(String category) {
    final l = category.toLowerCase();
    if (l.contains('food') || l.contains('grocer') || l.contains('restaurant')) {
      return Icons.shopping_cart_outlined;
    }
    if (l.contains('transport') || l.contains('uber') || l.contains('lyft')) {
      return Icons.directions_car_outlined;
    }
    if (l.contains('entertain') || l.contains('netflix') || l.contains('spotify')) {
      return Icons.play_circle_outline_rounded;
    }
    if (l.contains('shop') || l.contains('amazon')) return Icons.shopping_bag_outlined;
    if (l.contains('health') || l.contains('medical')) return Icons.fitness_center_rounded;
    if (l.contains('charit') || l.contains('donat')) return Icons.volunteer_activism_outlined;
    if (l.contains('income') || l.contains('salary') || l.contains('deposit')) {
      return Icons.credit_card_outlined;
    }
    return Icons.receipt_outlined;
  }

  static String _dateLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (date.year == now.year) return DateFormat('EEEE, MMMM d').format(date);
    return DateFormat('EEEE, MMMM d, yyyy').format(date);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(categoryNamesProvider);
    final items = <Object>[];
    String? lastLabel;
    for (final tx in transactions) {
      final label = _dateLabel(tx.date);
      if (label != lastLabel) {
        items.add(label);
        lastLabel = label;
      }
      items.add(tx);
    }
    if (isLoadingMore) {
      for (var i = 0; i < 3; i++) items.add(_SkeletonSentinel(i));
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20, 8, 20, MediaQuery.of(context).padding.bottom + 24,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];

        if (item is String) {
          return Padding(
            padding: EdgeInsets.only(top: i == 0 ? 4 : 20, bottom: 10),
            child: Text(
              item,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: NafiaColors.textSecondary,
                letterSpacing: 0.2,
              ),
            ),
          );
        }

        if (item is _SkeletonSentinel) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: _TransactionSkeleton(),
          );
        }

        final tx = item as Transaction;
        final isIncome = tx.type == TransactionType.income;
        final category = names[tx.categoryName] ?? tx.categoryName;
        final color = isIncome ? NafiaColors.brand : _categoryColor(category);
        final icon =
            isIncome ? Icons.credit_card_outlined : _categoryIcon(category);
        final iconUrl = tx.categoryIconUrl;
        final hasTime = tx.datetime != null;
        final timeStr = hasTime ? DateFormat.jm().format(tx.datetime!) : null;
        final subtitle = timeStr != null ? '$category · $timeStr' : category;
        final amountDisplay =
            '${isIncome ? '+' : '-'}${NumberFormat.currency(symbol: r'$', decimalDigits: 2).format(tx.amount)}';

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: NafiaColors.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: NafiaShadows.card,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: iconUrl != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: CachedNetworkImage(
                            imageUrl: iconUrl,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) =>
                                Icon(icon, color: color, size: 18),
                          ),
                        )
                      : Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: NafiaColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11,
                          color: NafiaColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  amountDisplay,
                  style: GoogleFonts.dmMono(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color:
                        isIncome ? NafiaColors.brand : NafiaColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SkeletonSentinel {
  final int index;
  const _SkeletonSentinel(this.index);
}

// ── No accounts placeholder ───────────────────────────────────────────────────

class _NoAccountsPlaceholder extends StatelessWidget {
  const _NoAccountsPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: NafiaColors.surfaceElevated,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.account_balance_outlined,
              size: 32,
              color: NafiaColors.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No accounts connected',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: NafiaColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Link a bank account to see your transactions',
            style: TextStyle(fontSize: 14, color: NafiaColors.textMuted),
          ),
        ],
      ),
    );
  }
}

// ── Skeleton list ─────────────────────────────────────────────────────────────

class _TransactionSkeletonList extends StatelessWidget {
  const _TransactionSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      itemCount: 8,
      itemBuilder: (context, i) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: i % 4 == 0
              ? _SkeletonDateHeader(wide: i == 0)
              : const _TransactionSkeleton(),
        );
      },
    );
  }
}

class _SkeletonDateHeader extends StatefulWidget {
  final bool wide;
  const _SkeletonDateHeader({required this.wide});

  @override
  State<_SkeletonDateHeader> createState() => _SkeletonDateHeaderState();
}

class _SkeletonDateHeaderState extends State<_SkeletonDateHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.25, end: 0.6).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 10),
          child: Opacity(
            opacity: _opacity.value,
            child: Container(
              height: 12,
              width: widget.wide ? 56 : 88,
              decoration: BoxDecoration(
                color: NafiaColors.borderLight,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TransactionSkeleton extends StatefulWidget {
  const _TransactionSkeleton();

  @override
  State<_TransactionSkeleton> createState() => _TransactionSkeletonState();
}

class _TransactionSkeletonState extends State<_TransactionSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (context, _) => Opacity(
          opacity: _opacity.value,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: NafiaColors.surface,
              borderRadius: BorderRadius.circular(18),
              boxShadow: NafiaShadows.card,
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: NafiaColors.borderLight,
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 13,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: NafiaColors.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 11,
                        width: 100,
                        decoration: BoxDecoration(
                          color: NafiaColors.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      height: 13,
                      width: 60,
                      decoration: BoxDecoration(
                        color: NafiaColors.borderLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 11,
                      width: 40,
                      decoration: BoxDecoration(
                        color: NafiaColors.borderLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Filter sheet ──────────────────────────────────────────────────────────────

class _FilterSheet extends StatefulWidget {
  final TransactionFilter initial;
  final List<CategoryInfo> categories;

  const _FilterSheet({required this.initial, required this.categories});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String _sortBy;
  late int? _month;
  late String? _type;
  late String? _category;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static const _typeOptions = [
    (null, 'All'),
    ('income', 'Income'),
    ('expense', 'Expenses'),
  ];

  @override
  void initState() {
    super.initState();
    _sortBy = widget.initial.sortBy;
    _month = widget.initial.month;
    _type = widget.initial.type;
    _category = widget.initial.category;
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: NafiaColors.textSecondary,
            letterSpacing: 0.4,
          ),
        ),
      );

  Widget _sortButton(String value, String label) {
    final active = _sortBy == value;
    return GestureDetector(
      onTap: () => setState(() => _sortBy = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active ? NafiaColors.brand : NafiaColors.muted,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : NafiaColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _pill(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8, bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? NafiaColors.brand : NafiaColors.muted,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : NafiaColors.textMuted,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.70),
      decoration: const BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: NafiaColors.muted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Filter Transactions',
                style: GoogleFonts.fraunces(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textPrimary,
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: NafiaColors.border),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('SORT BY'),
                  Row(
                    children: [
                      Expanded(
                          child: _sortButton('newest', 'Newest First')),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _sortButton('oldest', 'Oldest First')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                          child: _sortButton('highest', 'Highest Amount')),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _sortButton('lowest', 'Lowest Amount')),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle('MONTH'),
                  Wrap(
                    children: [
                      _pill('All', _month == null,
                          () => setState(() => _month = null)),
                      for (var i = 0; i < _months.length; i++)
                        _pill(
                          _months[i],
                          _month == i + 1,
                          () => setState(() =>
                              _month = (_month == i + 1) ? null : i + 1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle('TRANSACTION TYPE'),
                  Row(
                    children: _typeOptions.map((o) {
                      final active = _type == o.$1;
                      final isLast = o == _typeOptions.last;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: isLast ? 0 : 8),
                          child: GestureDetector(
                            onTap: () => setState(() => _type = o.$1),
                            child: Container(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: active
                                    ? NafiaColors.brand
                                    : NafiaColors.muted,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                o.$2,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? Colors.white
                                      : NafiaColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  if (widget.categories.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('CATEGORY'),
                    Wrap(
                      children: [
                        _pill('All', _category == null,
                            () => setState(() => _category = null)),
                        for (final cat in widget.categories)
                          _pill(
                            cat.name,
                            _category == cat.id,
                            () => setState(() => _category =
                                (_category == cat.id) ? null : cat.id),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: NafiaColors.border),
          Padding(
            padding:
                EdgeInsets.fromLTRB(20, 12, 20, 12 + bottomPadding),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context)
                        .pop(const TransactionFilter()),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        border: Border.all(
                            color: NafiaColors.border, width: 1.5),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: NafiaColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(
                      TransactionFilter(
                        sortBy: _sortBy,
                        month: _month,
                        type: _type,
                        category: _category,
                      ),
                    ),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: NafiaColors.brand,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'Apply',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

/// Converts a Plaid PRIMARY category key to a human-readable label.
/// e.g. "FOOD_AND_DRINK" → "Food & Drink"
String formatPrimaryCategory(String key) {
  const connectors = {'AND': '&', 'AND_NON': '& Non'};
  return key
      .split('_')
      .map((w) => connectors[w] ?? (w[0] + w.substring(1).toLowerCase()))
      .join(' ');
}
