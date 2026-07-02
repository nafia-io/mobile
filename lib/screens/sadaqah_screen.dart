import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../providers/donation_provider.dart';
import '../widgets/sadaqah/sadaqah_widgets.dart';

class SadaqahScreen extends ConsumerStatefulWidget {
  const SadaqahScreen({super.key});

  @override
  ConsumerState<SadaqahScreen> createState() => _SadaqahScreenState();
}

class _SadaqahScreenState extends ConsumerState<SadaqahScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final notifier = ref.read(donationProvider.notifier);
      await notifier.checkPaymentStatus();
      await notifier.fetchRecentDonations();
      await notifier.fetchRecurring();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(donationProvider);
    final recentDonations = state.recentDonations.take(6).toList();
    final recurringDonations = state.recurringDonations;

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
          'Sadaqah',
          style: TextStyle(
            color: NafiaColors.textPrimary,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  'New sadaqah, previous donations, and recurring schedules live here.',
                  style: TextStyle(fontSize: 13, color: NafiaColors.textMuted),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: SadaqahActionCard(
                        title: 'New Sadaqah',
                        subtitle: 'Choose a masjid and fund',
                        icon: Icons.favorite_rounded,
                        gradient: NafiaGradients.brandSoft,
                        onTap: () => context.push('/donate'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SadaqahActionCard(
                        title: 'Manage Previous',
                        subtitle: 'Review past donations',
                        icon: Icons.history_rounded,
                        gradient: const LinearGradient(
                          colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        onTap: () => _scrollToKey(context, _sadaqahHistoryKey),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: Text(
                  'Recurring Sadaqah',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ),
            if (recurringDonations.isEmpty)
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: SadaqahEmptyCard(
                    title: 'No recurring Sadaqah yet',
                    subtitle: 'Set one up from the donation flow when ready.',
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: RecurringDonationCard(
                        donation: recurringDonations[index],
                        paymentMethods: state.paymentMethods,
                        onEdit: (id, amount, paymentMethodId) => ref
                            .read(donationProvider.notifier)
                            .updateRecurring(
                              id,
                              amount: amount,
                              paymentMethodId: paymentMethodId,
                            ),
                        onCancel: (id) => ref
                            .read(donationProvider.notifier)
                            .cancelRecurring(id),
                      ),
                    ),
                    childCount: recurringDonations.length,
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                key: _sadaqahHistoryKey,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: const Text(
                  'Recent Sadaqah',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ),
            if (recentDonations.isEmpty)
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: SadaqahEmptyCard(
                    title: 'No Sadaqah history yet',
                    subtitle: 'Past donations will appear here.',
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: DonationHistoryCard(
                        donation: recentDonations[index],
                      ),
                    ),
                    childCount: recentDonations.length,
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ),
    );
  }
}

final GlobalKey _sadaqahHistoryKey = GlobalKey();

void _scrollToKey(BuildContext context, GlobalKey key) {
  final targetContext = key.currentContext;
  if (targetContext == null) return;
  Scrollable.ensureVisible(
    targetContext,
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeOutCubic,
    alignment: 0.05,
  );
}
