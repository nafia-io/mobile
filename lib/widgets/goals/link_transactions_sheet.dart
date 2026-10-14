import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/theme.dart';
import '../../models/goal.dart';
import '../../models/transaction.dart';
import '../../providers/amanah_provider.dart';
import '../../providers/amanah_summary_provider.dart';
import '../../providers/goals_provider.dart';
import '../../providers/scoped_transactions_provider.dart';
import '../../services/api_service.dart';
import '../top_toast.dart';
import '../wallet_transaction_card.dart';
import 'create/create_widgets.dart' show SelectMark;

/// Opens the picker that links transactions to a pay-down goal: the user's expenses, searchable and
/// loaded a page at a time like every other list, several at once. Each one linked is a payment on the
/// debt (the server records it, converted into the debt's currency on the day it was made). Resolves
/// to how many were linked.
Future<int?> showLinkTransactionsSheet(BuildContext context, {required Goal goal}) {
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => LinkTransactionsSheet(goal: goal),
  );
}

class LinkTransactionsSheet extends ConsumerStatefulWidget {
  final Goal goal;
  const LinkTransactionsSheet({super.key, required this.goal});

  @override
  ConsumerState<LinkTransactionsSheet> createState() => _LinkTransactionsSheetState();
}

class _LinkTransactionsSheetState extends ConsumerState<LinkTransactionsSheet> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  final _picked = <String>{};
  bool _linking = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
        ref.read(expenseSearchProvider(_query).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = text.trim());
    });
  }

  bool _alreadyHere(Transaction tx) => tx.goalId == widget.goal.id;

  void _toggle(Transaction tx) {
    if (_linking || _alreadyHere(tx)) return;
    setState(() => _picked.contains(tx.id) ? _picked.remove(tx.id) : _picked.add(tx.id));
  }

  Future<void> _link() async {
    setState(() => _linking = true);
    var linked = 0;
    String? firstError;
    for (final id in _picked) {
      try {
        await TransactionsApi.setTransactionGoalLink(id, widget.goal.id);
        linked++;
      } catch (e) {
        firstError ??= e.toString().replaceFirst('Exception: ', '');
      }
    }
    if (linked > 0) {
      // What a debt has paid, and so everything that reads it, moves: the goal (which refreshes the
      // goal's own list and outlook), the debt, and what the month sets aside.
      ref.invalidate(amanahProvider);
      ref.invalidate(amanahSummaryProvider);
      await ref.read(goalsProvider.notifier).fetch();
    }
    if (!mounted) return;
    if (firstError != null) {
      showTopToast(
        context,
        message: linked == 0 ? 'Couldn’t link: $firstError' : 'Linked $linked, but not ${_picked.length - linked}: $firstError',
      );
    }
    if (linked > 0 || firstError == null) {
      Navigator.of(context).pop(linked);
    } else {
      setState(() => _linking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final state = ref.watch(expenseSearchProvider(_query));
    final rows = state.items;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return FractionallySizedBox(
      heightFactor: 0.9,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(width: 36, height: 4, decoration: BoxDecoration(color: nc.border, borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Link transactions', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: nc.textPrimary)),
                    const SizedBox(height: 2),
                    Text(
                      'Pick the payments you made toward ${widget.goal.name}. Each counts as a contribution.',
                      style: TextStyle(fontSize: 12, height: 1.4, color: nc.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: TextField(
                key: const Key('link-search'),
                controller: _search,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search your transactions',
                  prefixIcon: Icon(Icons.search_rounded, color: nc.textMuted),
                  isDense: true,
                ),
              ),
            ),
            Expanded(
              child: state.isLoading
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2, color: NafiaColors.brand))
                  : state.error != null && rows.isEmpty
                  ? Center(child: Text('Could not load transactions', style: TextStyle(fontSize: 13, color: nc.textMuted)))
                  : rows.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          _query.isEmpty ? 'No expenses to link yet.' : 'Nothing matches “$_query”.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: nc.textMuted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      key: const Key('link-list'),
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                      itemCount: rows.length + (state.isLoadingMore ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        if (i >= rows.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: NafiaColors.brand))),
                          );
                        }
                        final tx = rows[i];
                        final here = _alreadyHere(tx);
                        final elsewhere = tx.goalId != null && !here;
                        return Row(
                          key: Key('link-row-${tx.id}'),
                          children: [
                            SelectMark(on: here || _picked.contains(tx.id)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Opacity(
                                opacity: here ? 0.55 : 1,
                                child: WalletTransactionCard(
                                  tx: tx,
                                  showCategory: false,
                                  subtitleOverride: here
                                      ? 'Already linked here'
                                      : elsewhere
                                      ? 'Linked to another goal'
                                      : null,
                                  onTap: here ? null : () => _toggle(tx),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom * 0.5),
              decoration: BoxDecoration(color: nc.surface, border: Border(top: BorderSide(color: nc.border))),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  key: const Key('link-confirm'),
                  onPressed: _picked.isEmpty || _linking ? null : _link,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NafiaColors.brand,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: NafiaColors.brand.withValues(alpha: 0.35),
                    disabledForegroundColor: Colors.white70,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: _linking
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(
                          _picked.isEmpty ? 'Pick the payments to link' : 'Link ${_picked.length} ${_picked.length == 1 ? 'payment' : 'payments'}',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
