part of '../deen_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Amana Tab (wired to real Riverpod state)
// ─────────────────────────────────────────────────────────────────────────────

AmanahType amanahTypeFor(AmanaSubTab tab) =>
    tab == AmanaSubTab.debtsOwed ? AmanahType.DEBT_OWED : AmanahType.LOAN_GIVEN;

/// The pinned top of the Amana tab: the one-time "About Amana" banner plus the
/// Debts / Loans segmented control. Rendered once by [DeenScreen] above the
/// swipeable bodies (and faded out as the user swipes on toward Sadaqah), so it
/// never duplicates per sub-page.
class AmanaChrome extends StatelessWidget {
  final AmanaSubTab subTab;
  final ValueChanged<AmanaSubTab> onSubTabChanged;

  const AmanaChrome({super.key, required this.subTab, required this.onSubTabChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DismissibleInfoBanner(
          storageKey: 'amana_about',
          title: 'About Amana',
          message:
              '"Fulfill all trusts." (Quran 4:58) — keep every debt you owe and '
              'every loan you\'ve given tracked with honesty and clarity.',
          icon: Icons.handshake_outlined,
          preset: InfoBannerPreset.gold,
          margin: const EdgeInsets.fromLTRB(20, 24, 20, 0),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: _SubTabBar(
            tabs: const ['Debts Owed', 'Loans Given'],
            selectedIndex: subTab.index,
            onTap: (i) => onSubTabChanged(AmanaSubTab.values[i]),
          ),
        ),
      ],
    );
  }
}

/// One Amana sub-tab's scrolling content (Debts Owed *or* Loans Given), minus
/// the chrome above. Mounted as pages 0 and 1 of the Deen [SwipeableTabView].
class AmanaSubTabBody extends ConsumerWidget {
  final AmanaSubTab subTab;
  const AmanaSubTabBody({super.key, required this.subTab});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(amanahProvider);
    final type = amanahTypeFor(subTab);
    final active = state.byType(type);
    final settledCount = state.completedByType(type).length;
    final fallbackCurrency = ref.watch(primaryCurrencyProvider);

    final showSkeleton = state.isLoading && state.records.isEmpty;
    final showError = !showSkeleton && state.error != null && state.records.isEmpty;

    // A load failure gets the standard full-bleed retry state, nothing else.
    if (showError) {
      return CustomScrollView(
        slivers: [NavAwareEmptyState(child: FetchErrorState(onRetry: () => ref.read(amanahProvider.notifier).fetch()))],
      );
    }

    final slivers = <Widget>[];

    // Aggregates: above the lazily-paged list, never appended after it (the
    // GoalsScreen / HomeScreen overview pattern). Shown whenever there's
    // anything at all — active rows or settled history.
    if (!showSkeleton && (active.isNotEmpty || settledCount > 0)) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _AmanaOverview(
              subTab: subTab,
              active: active,
              settledCount: settledCount,
              fallbackCurrency: fallbackCurrency,
              onViewSettled: settledCount == 0 ? null : () => _showCompletedSheet(context, subTab, type),
            ),
          ),
        ),
      );
    }

    // Empty: the app's standard AppEmptyState, centred in the visible area. No
    // CTA button — the floating "+" already records a debt/loan.
    if (!showSkeleton && active.isEmpty) {
      final isDebt = subTab == AmanaSubTab.debtsOwed;
      slivers.add(
        NavAwareEmptyState(
          child: AppEmptyState(
            icon: isDebt ? Icons.receipt_long_rounded : Icons.volunteer_activism_rounded,
            accentColor: isDebt ? context.nc.negative : context.nc.positive,
            title: isDebt ? 'No debts to track' : 'No loans to track',
            message: isDebt
                ? 'Tap + to record money or items you owe someone and follow what\'s left to repay.'
                : 'Tap + to record money or items you\'ve lent out and follow what\'s been paid back.',
          ),
        ),
      );
      return CustomScrollView(slivers: slivers);
    }

    if (!showSkeleton && active.isNotEmpty) {
      slivers.add(
        const SliverToBoxAdapter(
          child: Padding(padding: EdgeInsets.fromLTRB(22, 24, 22, 10), child: _SectionLabel('OUTSTANDING')),
        ),
      );
    }

    if (showSkeleton) {
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          sliver: SliverList.builder(
            itemCount: 4,
            itemBuilder: (context, i) => Padding(
              padding: EdgeInsets.only(bottom: i == 3 ? 0 : 12),
              child: const _AmanahCardSkeleton(),
            ),
          ),
        ),
      );
    } else if (active.isNotEmpty) {
      // Rows slide + fade in when a debt/loan is created or reopened, and
      // collapse out when one is deleted or marked settled — the app's
      // standard list-item motion (see AnimatedSliverList / AnimatedListSlot).
      slivers.add(
        AnimatedSliverList<AmanahRecord>(
          items: active,
          keyOf: (r) => r.id,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          itemBuilder: (context, record) => _AmanaCard(record: record),
        ),
      );
    }

    // Trailing space that clears the floating +. It doubles as the viewport
    // filler so a short list (1–2 debts) still overflows enough for the
    // collapsing Deen header to fully unwind — otherwise its paint translate
    // keeps the last row clipped. As the fill child (not a separate sliver) it
    // never stacks into an oversized empty gap.
    slivers.add(
      SliverFillRemaining(hasScrollBody: false, child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 96)),
    );

    return CustomScrollView(slivers: slivers);
  }
}

void showAmanahRecordSheet(BuildContext context, {AmanahRecord? record, required AmanahType type}) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Consumer(
      builder: (_, ref, __) => _RecordSheet(
        type: type,
        existing: record,
        currency: record?.currency ?? ref.watch(primaryCurrencyProvider),
        onSave: (desc, amount, counterparty, dueDate, notes, currency, createGoal) async {
          if (record != null) {
            // Currency is set once at creation — the server ignores it on
            // update, so it isn't forwarded here.
            await ref
                .read(amanahProvider.notifier)
                .update(
                  record.id,
                  description: desc,
                  amount: amount,
                  counterparty: counterparty,
                  dueDate: dueDate,
                  notes: notes,
                );
          } else {
            await ref
                .read(amanahProvider.notifier)
                .create(
                  type: type.name,
                  description: desc,
                  amount: amount,
                  counterparty: counterparty,
                  dueDate: dueDate,
                  notes: notes,
                  currency: currency,
                  createGoal: createGoal,
                );
          }
        },
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Completed items sheet
// ─────────────────────────────────────────────────────────────────────────────

void _showCompletedSheet(BuildContext context, AmanaSubTab subTab, AmanahType type) {
  final title = subTab == AmanaSubTab.debtsOwed ? 'Settled Debts' : 'Settled Loans';
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Consumer(
      builder: (_, ref, __) {
        final records = ref.watch(amanahProvider).completedByType(type);
        return _CompletedSheet(title: title, records: records);
      },
    ),
  );
}

class _CompletedSheet extends StatelessWidget {
  final String title;
  final List<AmanahRecord> records;

  const _CompletedSheet({required this.title, required this.records});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: context.nc.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(color: context.nc.muted, shape: BoxShape.circle),
                      child: Icon(Icons.close_rounded, size: 18, color: context.nc.textMuted),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: records.isEmpty
                  ? Center(
                      child: Text(
                        'No completed items yet',
                        style: TextStyle(fontSize: 14, color: context.nc.textMuted),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.paddingOf(context).bottom + 24),
                      itemCount: records.length,
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _CompletedAmanahTile(record: records[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
