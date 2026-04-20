import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/donation.dart';
import '../providers/donation_provider.dart';

class GivingScreen extends ConsumerStatefulWidget {
  const GivingScreen({super.key});

  @override
  ConsumerState<GivingScreen> createState() => _GivingScreenState();
}

class _GivingScreenState extends ConsumerState<GivingScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(donationProvider.notifier).fetchRecurring(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final recurring = ref.watch(donationProvider).recurringDonations;
    final paymentMethods = ref.watch(donationProvider).paymentMethods;

    return Scaffold(
      backgroundColor: NafiaColors.scaffold,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            // ── Header ──────────────────────────────────────────────────
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
                child: Text(
                  'Giving',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -1.0,
                  ),
                ),
              ),
            ),

            // ── Zakat hero ───────────────────────────────────────────────
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
              sliver: SliverToBoxAdapter(child: _ZakatHeroCard()),
            ),

            // ── Ways to give label ───────────────────────────────────────
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: Text(
                  'Ways to Give',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
            ),

            // ── Sadaqah card ─────────────────────────────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              sliver: SliverToBoxAdapter(
                child: _SadaqahCard(onTap: () => context.push('/donate')),
              ),
            ),

            // ── Recurring donations section ──────────────────────────────
            if (recurring.isNotEmpty) ...[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
                  child: Row(
                    children: [
                      Text(
                        'Recurring Sadaqah',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: NafiaColors.textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(width: 7),
                      Text(
                        'صدقة',
                        style: TextStyle(
                          fontSize: 13,
                          color: NafiaColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _RecurringDonationCard(
                        donation: recurring[i],
                        paymentMethods: paymentMethods,
                        onEdit: (id, amount, pmId) => ref
                            .read(donationProvider.notifier)
                            .updateRecurring(
                              id,
                              amount: amount,
                              paymentMethodId: pmId,
                            ),
                        onCancel: (id) => ref
                            .read(donationProvider.notifier)
                            .cancelRecurring(id),
                      ),
                    ),
                    childCount: recurring.length,
                  ),
                ),
              ),
            ],

            // ── Round Up card ────────────────────────────────────────────
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverToBoxAdapter(child: _RoundUpCard()),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ),
    );
  }
}

// ── Recurring donation card ───────────────────────────────────────────────────
class _RecurringDonationCard extends StatelessWidget {
  final RecurringDonation donation;
  final List<SavedPaymentMethod> paymentMethods;
  final Future<bool> Function(String id, int? amount, String? pmId) onEdit;
  final Future<bool> Function(String id) onCancel;

  const _RecurringDonationCard({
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
          boxShadow: NafiaShadows.card,
          border: Border.all(color: NafiaColors.border),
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  donation.formattedAmount,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: NafiaColors.brandLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    donation.intervalLabel,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.brand,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            const Icon(
              Icons.chevron_right_rounded,
              color: NafiaColors.textMuted,
              size: 18,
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

// ── Manage recurring sheet ────────────────────────────────────────────────────
class _ManageRecurringSheet extends StatefulWidget {
  final RecurringDonation donation;
  final List<SavedPaymentMethod> paymentMethods;
  final Future<bool> Function(String id, int? amount, String? pmId) onSave;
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
  late final TextEditingController _amountCtrl;
  late String _selectedPmId;
  bool _saving = false;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    final dollars = widget.donation.amount / 100.0;
    _amountCtrl = TextEditingController(
      text: dollars == dollars.truncateToDouble()
          ? dollars.toInt().toString()
          : dollars.toStringAsFixed(2),
    );
    _selectedPmId = widget.donation.paymentMethodId;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _amountCtrl.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final dollars = double.tryParse(text);
    if (dollars == null || dollars <= 0) return;
    final newCents = (dollars * 100).round();

    setState(() => _saving = true);
    final amountChanged = newCents != widget.donation.amount;
    final pmChanged = _selectedPmId != widget.donation.paymentMethodId;

    final ok = await widget.onSave(
      widget.donation.id,
      amountChanged ? newCents : null,
      pmChanged ? _selectedPmId : null,
    );
    if (mounted) {
      setState(() => _saving = false);
      if (ok) Navigator.of(context).pop();
    }
  }

  Future<void> _cancelDonation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Cancel Recurring Donation?'),
        content: Text(
          'Your ${widget.donation.formattedAmount} ${widget.donation.intervalLabel.toLowerCase()} '
          'donation to ${widget.donation.masjidName} will be stopped.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: NafiaColors.negative),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Cancel Donation'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _cancelling = true);
    final ok = await widget.onCancel(widget.donation.id);
    if (mounted) {
      setState(() => _cancelling = false);
      if (ok) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    // pm is looked up inline per list item below — no separate variable needed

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
            // Handle bar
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

            // Context header
            Row(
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
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.donation.masjidName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: NafiaColors.textPrimary,
                        ),
                      ),
                      Text(
                        '${widget.donation.fundName} · ${widget.donation.intervalLabel}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: NafiaColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Amount field
            const Text(
              'Amount',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: NafiaColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: NafiaColors.scaffold,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: NafiaColors.border),
              ),
              child: Row(
                children: [
                  const Text(
                    '\$',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: NafiaColors.textMuted,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: NafiaColors.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.fromLTRB(8, 12, 0, 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Payment method row
            if (widget.paymentMethods.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text(
                'Payment Method',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: NafiaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: NafiaColors.scaffold,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: NafiaColors.border),
                ),
                clipBehavior: Clip.hardEdge,
                child: Column(
                  children: widget.paymentMethods.map((m) {
                    final sel = m.paymentMethodId == _selectedPmId;
                    return GestureDetector(
                      onTap: () =>
                          setState(() => _selectedPmId = m.paymentMethodId),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        color: sel
                            ? NafiaColors.brandLight
                            : NafiaColors.scaffold,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 24,
                              decoration: BoxDecoration(
                                color: sel
                                    ? NafiaColors.brand
                                    : NafiaColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Center(
                                child: Text(
                                  '💳',
                                  style: TextStyle(fontSize: sel ? 12 : 11),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${m.brandLabel}  ••••  ${m.last4}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: sel
                                      ? NafiaColors.brand
                                      : NafiaColors.textPrimary,
                                ),
                              ),
                            ),
                            if (sel)
                              const Icon(
                                Icons.check_circle_rounded,
                                color: NafiaColors.brand,
                                size: 16,
                              ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],

            const SizedBox(height: 28),

            // Save button
            SizedBox(
              height: 52,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: NafiaGradients.brand,
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: NafiaShadows.brandGlow(),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: (_saving || _cancelling) ? null : _save,
                    child: Center(
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            )
                          : const Text(
                              'Save Changes',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Stop recurring donation — prominent outlined danger button
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: NafiaColors.negative,
                  side: const BorderSide(
                    color: NafiaColors.negative,
                    width: 1.5,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: (_saving || _cancelling) ? null : _cancelDonation,
                icon: _cancelling
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: NafiaColors.negative,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.stop_circle_outlined, size: 20),
                label: _cancelling
                    ? const Text('Stopping...')
                    : const Text(
                        'Stop This Donation',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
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

// ── Zakat hero card ───────────────────────────────────────────────────────────
class _ZakatHeroCard extends StatefulWidget {
  const _ZakatHeroCard();

  @override
  State<_ZakatHeroCard> createState() => _ZakatHeroCardState();
}

class _ZakatHeroCardState extends State<_ZakatHeroCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFD97706), Color(0xFFEA580C)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFD97706).withValues(alpha: 0.35),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.hardEdge,
          child: Stack(
            children: [
              // Decorative orb
              Positioned(
                right: -40,
                top: -40,
                child: Container(
                  width: 160,
                  height: 160,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
              ),
              Positioned(
                right: -12,
                bottom: -20,
                child: Icon(
                  Icons.stars_rounded,
                  size: 120,
                  color: Colors.white.withValues(alpha: 0.07),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Icon + title + arabic inline
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.20),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(
                            Icons.stars_rounded,
                            color: Colors.white,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Zakat',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: -0.6,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'زكاة',
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: Colors.white60,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'Obligatory alms · 2.5% annually',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white60,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Estimated amount
                    const Text(
                      'Estimated due this year',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white60,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      r'~$1,847',
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -1.5,
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Breakdown chips row
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _StatChip(
                            icon: Icons.account_balance_rounded,
                            label: 'Savings',
                            value: r'$73,880',
                          ),
                          const SizedBox(width: 8),
                          _StatChip(
                            icon: Icons.balance_rounded,
                            label: 'Nisab',
                            value: r'~$5,340',
                          ),
                          const SizedBox(width: 8),
                          _StatChip(
                            icon: Icons.percent_rounded,
                            label: 'Rate',
                            value: '2.5%',
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Auto-calculated note
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 13,
                          color: Colors.white.withValues(alpha: 0.60),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'Auto-calculated from your connected accounts',
                          style: TextStyle(fontSize: 12, color: Colors.white60),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // CTA
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Calculate & Pay',
                            style: TextStyle(
                              color: Color(0xFFD97706),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          SizedBox(width: 5),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: Color(0xFFD97706),
                            size: 14,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Sadaqah card ──────────────────────────────────────────────────────────────
class _SadaqahCard extends StatefulWidget {
  final VoidCallback onTap;

  const _SadaqahCard({required this.onTap});

  @override
  State<_SadaqahCard> createState() => _SadaqahCardState();
}

class _SadaqahCardState extends State<_SadaqahCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: Container(
          decoration: BoxDecoration(
            gradient: NafiaGradients.brandSoft,
            borderRadius: BorderRadius.circular(22),
            boxShadow: NafiaShadows.brandGlow(),
          ),
          clipBehavior: Clip.hardEdge,
          child: Stack(
            children: [
              Positioned(
                right: -18,
                bottom: -18,
                child: Icon(
                  Icons.favorite_rounded,
                  size: 110,
                  color: Colors.white.withValues(alpha: 0.07),
                ),
              ),
              Positioned(
                top: -24,
                right: 50,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.20),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.favorite_rounded,
                            color: Colors.white,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 11),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sadaqah',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -0.5,
                              ),
                            ),
                            Text(
                              'صدقة  ·  Voluntary charity',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white60,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Give now',
                                style: TextStyle(
                                  color: NafiaColors.brand,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              SizedBox(width: 4),
                              Icon(
                                Icons.arrow_forward_rounded,
                                color: NafiaColors.brand,
                                size: 13,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Give any amount, anytime. Choose a fund and masjid to support.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white70,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Round Up card ─────────────────────────────────────────────────────────────
class _RoundUpCard extends StatefulWidget {
  const _RoundUpCard();

  @override
  State<_RoundUpCard> createState() => _RoundUpCardState();
}

class _RoundUpCardState extends State<_RoundUpCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF059669), Color(0xFF0D9488)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF059669).withValues(alpha: 0.30),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.hardEdge,
          child: Stack(
            children: [
              Positioned(
                right: -24,
                bottom: -24,
                child: Icon(
                  Icons.currency_exchange_rounded,
                  size: 110,
                  color: Colors.white.withValues(alpha: 0.07),
                ),
              ),
              Positioned(
                top: -20,
                right: -20,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.currency_exchange_rounded,
                            color: Colors.white,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 11),
                        const Text(
                          'Round Up',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Every transaction gets rounded up to the nearest dollar. Spare change accumulates and goes straight to your masjid.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white70,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.shopping_bag_outlined,
                            size: 13,
                            color: Colors.white,
                          ),
                          SizedBox(width: 6),
                          Text(
                            r'$4.37 coffee  →  $0.63 donated',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Stat chip (used in Zakat hero) ────────────────────────────────────────────
class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _StatChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white70),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  color: Colors.white60,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
