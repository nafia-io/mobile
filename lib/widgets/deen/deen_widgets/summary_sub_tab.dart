part of '../deen_widgets.dart';

// ── Summary sub-tab ───────────────────────────────────────────────────────────

class _SadaqahSummaryTab extends ConsumerWidget {
  const _SadaqahSummaryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sadaqahProvider);
    final selectedMonth = ref.watch(selectedSadaqahMonthProvider);

    ref.listen(selectedSadaqahMonthProvider, (prev, next) {
      if (prev == null || prev.year != next.year || prev.month != next.month) {
        ref.read(sadaqahProvider.notifier).onMonthChanged();
      }
    });

    return RefreshIndicator(
      onRefresh: () => ref.read(sadaqahProvider.notifier).fetch(),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n is ScrollEndNotification && n.metrics.extentAfter < 200) {
            ref.read(sadaqahProvider.notifier).loadMore();
          }
          return false;
        },
        child: CustomScrollView(
          slivers: [
            // ── Month filter ──────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: MonthPill(
                    month: selectedMonth,
                    onTap: () => showMonthPicker(context, ref, selectedMonth, provider: selectedSadaqahMonthProvider),
                  ),
                ),
              ),
            ),

            // ── Your Sadaqah card ─────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: _SadaqahTotalCard(
                  total: state.total ?? 0,
                  currency: state.currency,
                  byCurrency: state.byCurrency,
                  unconvertible: state.unconvertible,
                  isLoading: state.isLoadingTotal && state.total == null,
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 20)),

            // ── Donations list ────────────────────────────────────────────────
            if (state.isLoadingItems && state.items.isEmpty && !state.loaded) ...[
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, __) => const Padding(padding: EdgeInsets.only(bottom: 10), child: TransactionSkeleton()),
                    childCount: 5,
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 120)),
            ] else if (state.error != null && state.items.isEmpty) ...[
              // SliverFillRemaining must be the last sliver — no spacer after it.
              NavAwareEmptyState(child: FetchErrorState(onRetry: () => ref.read(sadaqahProvider.notifier).fetch())),
            ] else if (state.items.isEmpty) ...[
              // SliverFillRemaining must be the last sliver — no spacer after it.
              const NavAwareEmptyState(child: _SadaqahEmptyList()),
            ] else ...[
              const SliverToBoxAdapter(
                child: DismissibleInfoBanner(
                  storageKey: 'sadaqah_feed_explainer',
                  title: 'What shows up here',
                  message:
                      'Donations you make, recurring gifts, round-ups, and any '
                      'transaction you flag as sadaqah — all in one place.',
                  margin: EdgeInsets.fromLTRB(16, 0, 16, 10),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, i) {
                    final item = state.items[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _SadaqahFeedItemCard(
                        item: item,
                        onTap: () => item.source == SadaqahSource.flagged
                            ? showTransactionDetail(context, item.toTransactionSeed())
                            : showSadaqahDonationDetail(context, item),
                      ),
                    );
                  }, childCount: state.items.length),
                ),
              ),
              if (state.isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 120)),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Unified feed row: donation (manual/recurring/round-up) or flagged tx ──────

class _SadaqahSourceMeta {
  final IconData icon;
  final Color color;
  final String label;
  const _SadaqahSourceMeta(this.icon, this.color, this.label);
}

const Map<SadaqahSource, _SadaqahSourceMeta> _sadaqahSourceMeta = {
  SadaqahSource.manual: _SadaqahSourceMeta(Icons.volunteer_activism_outlined, NafiaColors.brand, 'Donation'),
  SadaqahSource.recurring: _SadaqahSourceMeta(
    Icons.volunteer_activism_outlined,
    NafiaColors.brand,
    'Recurring donation',
  ),
  SadaqahSource.roundUp: _SadaqahSourceMeta(Icons.currency_exchange_rounded, NafiaColors.gold, 'Round-up'),
};

/// One row of the feed. Every kind — a gift, a recurring gift, a round-up, a flagged bank
/// transaction — is drawn by [WalletTransactionCard], so the tab reads as one list in the Wallet's own
/// format; what differs is the picture (a gift wears its masjid's logo) and the sheet a tap opens.
class _SadaqahFeedItemCard extends StatelessWidget {
  final SadaqahFeedItem item;
  final VoidCallback onTap;

  const _SadaqahFeedItemCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dateLabel = DateFormat('MMM d, yyyy').format(item.date);
    final isDonation = item.isDonation;
    // A gift names its masjid first, the date next, and how it was given only when that is not the
    // plain case; a flagged transaction is just its date, as in the Wallet.
    final subtitle = isDonation
        ? [
            if (item.charityName != null) item.charityName!,
            dateLabel,
            if (item.source != SadaqahSource.manual) _sadaqahSourceMeta[item.source]!.label,
          ].join(' · ')
        : dateLabel;
    final receipt = item.taxReceipt;

    return WalletTransactionCard(
      tx: item.toTransactionSeed(),
      subtitleOverride: subtitle,
      onTap: onTap,
      // The masjid's own icon (its monogram until one is uploaded) — never the generic glyph.
      leading: isDonation
          ? MasjidLogo.named(
              id: item.charityOrganizationId ?? 0,
              name: item.charityName ?? item.title,
              logoUrl: item.logoUrl,
              size: WalletTransactionCard.plateSize,
              radius: 14,
            )
          : null,
      // A receipt is waiting behind this row: the sheet downloads it.
      extraGlyphs: [
        if (receipt != null && !receipt.cancelled)
          (label: 'Tax receipt issued', icon: Icons.receipt_long_outlined, color: context.nc.textMuted),
      ],
    );
  }
}
