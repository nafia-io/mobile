import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../../../models/charity_organization.dart';
import '../../../models/donation.dart';
import '../../../models/donation_quote.dart';
import '../../../utils/currency_format.dart';
import '../../animated_banner.dart';
import '../../fetch_error.dart';
import '../../goals/create/create_widgets.dart';
import '../../nafia_switch.dart';
import '../../skeleton_text.dart';
import '../../tap_scale_button.dart';
import 'donate_parts.dart';

/// Question 4: review and give. What will happen, in words, each line tappable to change; the
/// card to pay with; whether to cover the fee; and the server's breakdown of every cent. Nothing
/// is charged until the pinned button, which names the total.
class DonateReviewStep extends StatelessWidget {
  final CharityOrganization org;
  final CharityFund fund;
  final String scheduleLabel;
  final int donationCents;
  final int feeCents;
  final String currency;
  final bool recurring;

  final List<SavedPaymentMethod> paymentMethods;
  final bool paymentMethodsLoading;
  final String? selectedPaymentMethodId;
  final ValueChanged<String> onSelectPaymentMethod;
  final VoidCallback? onAddCard;

  final bool coverFee;
  final VoidCallback onToggleCoverFee;

  final DonationQuote? quote;
  final bool quoteLoading;
  final bool quoteFailed;
  final VoidCallback onRetryQuote;

  final VoidCallback onChangeFund;
  final VoidCallback onChangeAmount;

  const DonateReviewStep({
    super.key,
    required this.org,
    required this.fund,
    required this.scheduleLabel,
    required this.donationCents,
    required this.feeCents,
    required this.currency,
    required this.recurring,
    required this.paymentMethods,
    required this.paymentMethodsLoading,
    required this.selectedPaymentMethodId,
    required this.onSelectPaymentMethod,
    required this.onAddCard,
    required this.coverFee,
    required this.onToggleCoverFee,
    required this.quote,
    required this.quoteLoading,
    required this.quoteFailed,
    required this.onRetryQuote,
    required this.onChangeFund,
    required this.onChangeAmount,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final divider = Divider(height: 1, thickness: 1, color: nc.border);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CreateHeading(title: 'Review and give', subtitle: 'Nothing is charged until you tap Give.'),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            color: nc.surface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: NafiaShadows.card,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ReviewSummaryLine(
                key: const Key('donate-review-fund'),
                leading: MasjidLogo(org: org, size: 40),
                caption: org.name,
                value: fund.label,
                onChange: onChangeFund,
              ),
              divider,
              ReviewSummaryLine(
                key: const Key('donate-review-schedule'),
                caption: 'How often',
                value: scheduleLabel,
                onChange: onChangeAmount,
              ),
              divider,
              ReviewSummaryLine(
                key: const Key('donate-review-amount'),
                caption: 'Your gift',
                value: '${formatMinorUnits(donationCents, currency)} ${currency.toUpperCase()}',
                onChange: onChangeAmount,
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const DonateSectionLabel('Pay with'),
        const SizedBox(height: 10),
        if (paymentMethodsLoading && paymentMethods.isEmpty) ...[
          const PaymentMethodRowSkeleton(),
          const SizedBox(height: 10),
        ] else
          for (final pm in paymentMethods) ...[
            PaymentMethodRow(
              method: pm,
              selected: pm.paymentMethodId == selectedPaymentMethodId,
              onTap: () => onSelectPaymentMethod(pm.paymentMethodId),
            ),
            const SizedBox(height: 10),
          ],
        AddCardRow(onTap: onAddCard, first: paymentMethods.isEmpty && !paymentMethodsLoading),
        const SizedBox(height: 22),
        _CoverFeeRow(
          on: coverFee,
          onTap: onToggleCoverFee,
          feeCents: feeCents,
          donationCents: donationCents,
          currency: currency,
          loading: quoteLoading,
        ),
        const SizedBox(height: 12),
        _DonationBreakdown(
          quote: quote,
          loading: quoteLoading,
          failed: quoteFailed,
          donationCents: donationCents,
          feeCents: feeCents,
          fallbackCurrency: currency,
          organizationName: org.name,
          totalLabel: recurring ? 'Charged each time' : 'Total charged',
          onRetry: onRetryQuote,
        ),
      ],
    );
  }
}

class ReviewSummaryLine extends StatelessWidget {
  final Widget? leading;
  final String caption;
  final String value;
  final VoidCallback? onChange;

  const ReviewSummaryLine({super.key, this.leading, required this.caption, required this.value, this.onChange});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: onChange != null,
      label: onChange == null ? '$caption: $value' : '$caption: $value. Change',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onChange,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 12)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: nc.textSecondary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: nc.textPrimary),
                        ),
                      ],
                    ),
                  ),
                  if (onChange != null) ...[
                    const SizedBox(width: 12),
                    Text(
                      'Change',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: nc.brandAccent),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _brandMark(String brand) => switch (brand.toLowerCase()) {
  'visa' => 'VISA',
  'mastercard' => 'MC',
  'amex' => 'AMEX',
  'discover' => 'DISC',
  _ => brand.length <= 4 ? brand.toUpperCase() : brand.substring(0, 4).toUpperCase(),
};

class PaymentMethodRow extends StatelessWidget {
  final SavedPaymentMethod method;
  final bool selected;
  final VoidCallback onTap;
  const PaymentMethodRow({super.key, required this.method, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final expiry =
        'Expires ${method.expMonth.toString().padLeft(2, '0')}/${(method.expYear % 100).toString().padLeft(2, '0')}';
    return Semantics(
      button: true,
      selected: selected,
      label: '${method.brandLabel} ending ${method.last4}, $expiry',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: AnimatedContainer(
          key: ValueKey('donate-card-${method.paymentMethodId}'),
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          decoration: BoxDecoration(
            color: selected ? nc.brandLight : nc.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: selected ? null : NafiaShadows.card,
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: nc.surface,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: nc.border),
                ),
                child: Text(
                  _brandMark(method.brand),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1A1F71),
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${method.brandLabel} •••• ${method.last4}',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(expiry, style: TextStyle(fontSize: 11.5, color: nc.textSecondary)),
                  ],
                ),
              ),
              SelectMark(on: selected),
            ],
          ),
        ),
      ),
    );
  }
}

class PaymentMethodRowSkeleton extends StatelessWidget {
  const PaymentMethodRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        children: [
          const SizedBox(width: 44, height: 30, child: SkeletonPulse(borderRadius: 7)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonText(
                  sample: 'Visa •••• 4242',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: nc.textPrimary),
                ),
                const SizedBox(height: 2),
                SkeletonText(
                  sample: 'Expires 08/28',
                  style: TextStyle(fontSize: 11.5, color: nc.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AddCardRow extends StatelessWidget {
  final VoidCallback? onTap;

  /// With no saved card it is the way forward, so it reads as the primary action.
  final bool first;

  /// What it says when it is the way forward (no saved card yet).
  final String firstLabel;
  const AddCardRow({super.key, required this.onTap, required this.first, this.firstLabel = 'Add a card to give'});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: 'Add a card',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          key: const Key('donate-add-card'),
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: first ? nc.brandLight : nc.surface.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: first ? nc.brandAccent.withValues(alpha: 0.35) : nc.border, width: 1.2),
          ),
          child: Row(
            children: [
              Icon(Icons.add_rounded, size: 20, color: nc.brandAccent),
              const SizedBox(width: 10),
              Text(
                first ? firstLabel : 'Add a card',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: nc.brandAccent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverFeeRow extends StatelessWidget {
  final bool on;
  final VoidCallback onTap;
  final int feeCents;
  final int donationCents;
  final String currency;
  final bool loading;

  const _CoverFeeRow({
    required this.on,
    required this.onTap,
    required this.feeCents,
    required this.donationCents,
    required this.currency,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final full = formatMinorUnits(donationCents, currency);
    final sub = on && feeCents > 0 && !loading
        ? 'Adds ${formatMinorUnits(feeCents, currency)} so the masjid gets the full $full.'
        : 'So the masjid gets the full $full.';
    return Semantics(
      toggled: on,
      label: 'Cover the processing fee. $sub',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          key: const Key('donate-cover-fee'),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: nc.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cover the processing fee',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(sub, style: TextStyle(fontSize: 12, height: 1.4, color: nc.textSecondary)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              IgnorePointer(
                child: NafiaSwitch(value: on, onChanged: (_) {}),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Every figure a donor is charged, from the server's quote rather than computed here: the gift,
/// any fee they cover, the total, and (when the charge is converted) the rate behind it, then who
/// keeps what.
class _DonationBreakdown extends StatelessWidget {
  final DonationQuote? quote;
  final bool loading;
  final bool failed;
  final int donationCents;
  final int feeCents;
  final String fallbackCurrency;
  final String organizationName;
  final String totalLabel;
  final VoidCallback onRetry;

  const _DonationBreakdown({
    required this.quote,
    required this.loading,
    required this.failed,
    required this.donationCents,
    required this.feeCents,
    required this.fallbackCurrency,
    required this.organizationName,
    required this.totalLabel,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final q = quote;
    if (failed && q == null) {
      return FetchErrorState(
        title: 'Couldn’t work out the total',
        subtitle: 'We couldn’t reach the server to check today’s rate and fees.',
        onRetry: onRetry,
      );
    }
    // The fund's currency, which is what the amount step collected in.
    final entered = q?.enteredCurrency ?? fallbackCurrency;
    final total = donationCents + feeCents;
    final note = TextStyle(fontSize: 11.5, height: 1.45, color: nc.textMuted);
    final strong = TextStyle(fontWeight: FontWeight.w700, color: nc.textPrimary);
    return Container(
      key: const Key('donate-breakdown'),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
      decoration: BoxDecoration(color: nc.muted.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Line(label: 'Your gift', value: formatMinorUnits(donationCents, entered)),
          // Mounted unconditionally so its exit can play when the donor turns covering off.
          AnimatedBanner(
            visible: feeCents > 0,
            child: feeCents > 0 ? _Line(label: 'Processing fee', value: formatMinorUnits(feeCents, entered)) : null,
          ),
          Divider(height: 12, thickness: 1, color: nc.border),
          _Line(label: totalLabel, value: '${formatMinorUnits(total, entered)} ${entered.toUpperCase()}', strong: true),
          if (loading && q == null) ...[const SizedBox(height: 8), SkeletonParagraph(style: note, lines: 2)],
          if (q != null) ...[
            if (q.isConverted) ...[
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  style: note,
                  children: [
                    const TextSpan(text: 'You’ll be charged '),
                    TextSpan(text: q.chargeLabel, style: strong),
                    TextSpan(
                      text:
                          ', an estimate at today’s rate (${q.rateLabel}). Your bank may add its own foreign transaction fee.',
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(
                style: note,
                children: [
                  TextSpan(
                    text: q.processingFeeCoveredByPlatform
                        ? 'Card processing is about ${q.processingFeeLabel}, and Nafia covers it. '
                        : 'Card processing is about ${q.processingFeeLabel}, taken from your gift. ',
                  ),
                  TextSpan(
                    text: q.platformFeeAmount > 0
                        ? 'Nafia keeps ${q.platformFeeLabel} to build and run the app. '
                        : 'Nafia keeps nothing from your gift. ',
                  ),
                  TextSpan(text: q.fundReceivesLabel, style: strong),
                  const TextSpan(text: ' reaches '),
                  TextSpan(text: organizationName, style: strong),
                  const TextSpan(text: '. Secured by Stripe.'),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final String label;
  final String value;
  final bool strong;
  const _Line({required this.label, required this.value, this.strong = false});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                color: strong ? nc.textPrimary : nc.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: NafiaNumberText.style(
              fontSize: strong ? 16 : 14,
              fontWeight: FontWeight.w600,
              color: nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
