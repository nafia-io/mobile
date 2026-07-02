import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/donation.dart';

// ── Action card (new sadaqah / manage previous) ───────────────────────────────

class SadaqahActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Gradient gradient;
  final VoidCallback onTap;

  const SadaqahActionCard({
    super.key,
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

// ── Donation history row ──────────────────────────────────────────────────────

class DonationHistoryCard extends StatelessWidget {
  final DonationResponse donation;

  const DonationHistoryCard({super.key, required this.donation});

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

// ── Recurring donation card ───────────────────────────────────────────────────

class RecurringDonationCard extends StatelessWidget {
  final RecurringDonation donation;
  final List<SavedPaymentMethod> paymentMethods;
  final Future<bool> Function(String id, int? amount, String? paymentMethodId)
  onEdit;
  final Future<bool> Function(String id) onCancel;

  const RecurringDonationCard({
    super.key,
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

// ── Empty state card ──────────────────────────────────────────────────────────

class SadaqahEmptyCard extends StatelessWidget {
  final String title;
  final String subtitle;

  const SadaqahEmptyCard({
    super.key,
    required this.title,
    required this.subtitle,
  });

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

// ── Manage recurring sheet (private — opened by RecurringDonationCard) ────────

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
