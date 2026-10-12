import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../../../models/charity_organization.dart';
import '../../../models/donation.dart';
import '../../../models/donation_quote.dart';
import '../../../utils/currency_format.dart';
import '../../animated_banner.dart';
import '../../fetch_error.dart';
import '../../goals/create/create_widgets.dart';
import '../../info_sheet.dart';
import '../../nafia_switch.dart';
import '../../skeleton_text.dart';
import '../../tap_scale_button.dart';
import '../../tax_receipts/tax_receipt_badge.dart';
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
    final noPlatformFee = quote != null && quote!.platformFeeAmount == 0 && quote!.coveredFeeAmount == 0;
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
        if (org.taxReceipts != null) ...[
          const SizedBox(height: 12),
          TaxReceiptBadge.full(info: org.taxReceipts, charityName: org.name),
        ],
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
        // A fund with no platform fee has nothing to cover: no switch that does nothing.
        AnimatedBanner(
          visible: !noPlatformFee,
          child: noPlatformFee
              ? null
              : Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _CoverFeeRow(
                    on: coverFee,
                    onTap: onToggleCoverFee,
                    feeCents: feeCents,
                    platformFeeCents: quote?.platformFeeAmount ?? 0,
                    donationCents: donationCents,
                    currency: currency,
                    loading: quoteLoading,
                  ),
                ),
        ),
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

  /// What the donor adds on top while covering (zero while it is off).
  final int feeCents;

  /// The platform fee the quote worked out: what comes off the masjid's share while it is off.
  final int platformFeeCents;
  final int donationCents;
  final String currency;
  final bool loading;

  const _CoverFeeRow({
    required this.on,
    required this.onTap,
    required this.feeCents,
    required this.platformFeeCents,
    required this.donationCents,
    required this.currency,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final full = formatMinorUnits(donationCents, currency);
    // The fee covers Nafia and card processing. Either it comes out of the masjid's share, or the
    // donor pays it on top; there is no third option, so say both plainly.
    final sub = on && feeCents > 0 && !loading
        ? 'You add ${formatMinorUnits(feeCents, currency)} so the masjid receives the full $full.'
        : platformFeeCents > 0
        ? 'Otherwise the ${formatMinorUnits(platformFeeCents, currency)} comes out of the masjid’s share.'
        : 'Otherwise it comes out of the masjid’s share.';
    return Semantics(
      toggled: on,
      label: 'Cover the platform fee. $sub',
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
                      'Cover the platform fee',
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
    final platformFee = q?.platformFeeAmount ?? 0;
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
          // The platform fee is one thing — Nafia's share and the card processing — and goes one of
          // two ways: on top of the charge (the donor covers it) or off the masjid's share. The sign
          // and the switch above say which; the (i) says what the fee is.
          // Mounted unconditionally so each line's exit can play when the switch is flipped.
          AnimatedBanner(
            visible: feeCents > 0,
            child: feeCents > 0
                ? _Line(
                    label: 'Platform fee',
                    value: '+${formatMinorUnits(feeCents, entered)}',
                    info: _kPlatformFeeInfo,
                  )
                : null,
          ),
          AnimatedBanner(
            visible: feeCents == 0 && platformFee > 0,
            child: feeCents == 0 && platformFee > 0
                ? _Line(
                    label: 'Platform fee',
                    value: '−${formatMinorUnits(platformFee, entered)}',
                    muted: true,
                    info: _kPlatformFeeInfo,
                  )
                : null,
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
                  if (q.platformFeeAmount == 0) const TextSpan(text: 'There’s no platform fee on this fund. '),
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

/// What the platform fee is, in the sheet the (i) beside it opens: one sentence, so the breakdown itself stays
/// a list of figures.
const String _kPlatformFeeInfo = 'The platform fee covers Nafia and card processing by Stripe.';

class _Line extends StatelessWidget {
  final String label;
  final String value;
  final bool strong;

  /// A deduction that is shown but is not part of what the donor is charged.
  final bool muted;

  /// When set, an (i) beside the label opens an explanation sheet with this as its message.
  final String? info;
  const _Line({required this.label, required this.value, this.strong = false, this.muted = false, this.info});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final info = this.info;
    return Padding(
      // The (i) brings its own 36dp touch target, so the row doesn't pad above and below it as well.
      padding: EdgeInsets.symmetric(vertical: info == null ? 8 : 0),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                      color: strong ? nc.textPrimary : nc.textSecondary,
                    ),
                  ),
                ),
                if (info != null)
                  Semantics(
                    button: true,
                    label: 'About the $label',
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: const Key('donate-platform-fee-info'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => showInfoSheet(context, title: label, message: info),
                      child: SizedBox(
                        width: 40,
                        height: 36,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(Icons.info_outline_rounded, size: 16, color: nc.textMuted),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            value,
            style: NafiaNumberText.style(
              fontSize: strong ? 16 : 14,
              fontWeight: FontWeight.w600,
              color: muted ? nc.textSecondary : nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
