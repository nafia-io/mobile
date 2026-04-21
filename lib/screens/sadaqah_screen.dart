import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/donation.dart';
import '../providers/donation_provider.dart';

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
                      child: _ActionCard(
                        title: 'New Sadaqah',
                        subtitle: 'Choose a masjid and fund',
                        icon: Icons.favorite_rounded,
                        gradient: NafiaGradients.brandSoft,
                        onTap: () => context.push('/donate'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ActionCard(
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
                  child: _EmptyStateCard(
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
                      child: _RecurringCard(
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
                  child: _EmptyStateCard(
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
                      child: _DonationHistoryCard(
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

class _ActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Gradient gradient;
  final VoidCallback onTap;

  const _ActionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(18),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: SizedBox(
            height: 112,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: Colors.white, size: 16),
                  ),
                  const Spacer(),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DonationHistoryCard extends StatelessWidget {
  final DonationResponse donation;

  const _DonationHistoryCard({required this.donation});

  @override
  Widget build(BuildContext context) {
    final dateLabel = donation.createdAtDate != null
        ? DateFormat('MMM d, y').format(donation.createdAtDate!)
        : 'Recent';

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
              color: NafiaColors.brandLight,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.favorite_rounded,
              color: NafiaColors.brand,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sadaqah Donation',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dateLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    color: NafiaColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            donation.formattedAmount,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecurringCard extends StatelessWidget {
  final RecurringDonation donation;
  final List<SavedPaymentMethod> paymentMethods;
  final Future<bool> Function(String id, int? amount, String? paymentMethodId)
  onEdit;
  final Future<bool> Function(String id) onCancel;

  const _RecurringCard({
    required this.donation,
    required this.paymentMethods,
    required this.onEdit,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _showManageSheet(context),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: NafiaColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: NafiaColors.border),
          boxShadow: NafiaShadows.card,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: NafiaGradients.brandSoft,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.autorenew_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    donation.masjidName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    donation.fundName,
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
              donation.formattedAmount,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: NafiaColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showManageSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ManageRecurringSheet(
        donation: donation,
        paymentMethods: paymentMethods,
        onSave: onEdit,
        onCancel: onCancel,
      ),
    );
  }
}

class _ManageRecurringSheet extends StatefulWidget {
  final RecurringDonation donation;
  final List<SavedPaymentMethod> paymentMethods;
  final Future<bool> Function(String id, int? amount, String? paymentMethodId)
  onSave;
  final Future<bool> Function(String id) onCancel;

  const _ManageRecurringSheet({
    required this.donation,
    required this.paymentMethods,
    required this.onSave,
    required this.onCancel,
  });

  @override
  State<_ManageRecurringSheet> createState() => _ManageRecurringSheetState();
}

class _ManageRecurringSheetState extends State<_ManageRecurringSheet> {
  late final TextEditingController _amountController;
  bool _saving = false;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    final dollars = widget.donation.amount / 100.0;
    _amountController = TextEditingController(text: dollars.toStringAsFixed(2));
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountController.text);
    if (amount == null || amount <= 0) return;

    setState(() => _saving = true);
    final ok = await widget.onSave(
      widget.donation.id,
      (amount * 100).round(),
      null,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  Future<void> _cancelDonation() async {
    setState(() => _cancelling = true);
    final ok = await widget.onCancel(widget.donation.id);
    if (!mounted) return;
    setState(() => _cancelling = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: NafiaColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(
          24,
          12,
          24,
          MediaQuery.of(context).padding.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: NafiaColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              widget.donation.masjidName,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: NafiaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Amount'),
            ),
            const SizedBox(height: 18),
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
                    onTap: (_saving || _cancelling) ? null : _save,
                    child: Center(
                      child: _saving
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              'Save Changes',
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
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: (_saving || _cancelling) ? null : _cancelDonation,
              child: _cancelling
                  ? const Text('Stopping...')
                  : const Text('Stop This Donation'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  final String title;
  final String subtitle;

  const _EmptyStateCard({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NafiaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: NafiaColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 11, color: NafiaColors.textMuted),
          ),
        ],
      ),
    );
  }
}
