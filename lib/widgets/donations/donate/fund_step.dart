import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/charity_organization.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/charity_organizations_provider.dart';
import '../../goals/create/create_widgets.dart';
import '../../tax_receipts/tax_receipt_badge.dart';
import 'donate_parts.dart';

/// Question 2: which fund. The chosen masjid sits on top (banner, logo, a "Change" back to the
/// list); its funds follow, payable ones first. Tapping one is the answer.
class DonateFundStep extends ConsumerWidget {
  final CharityOrganization org;
  final int? selectedFundId;
  final ValueChanged<CharityFund> onPicked;

  /// A fund that can't be picked was tapped: not taking donations yet, or in [excludedFundIds].
  final ValueChanged<CharityFund> onUnavailable;
  final String subtitle;

  /// Funds already chosen elsewhere in the flow, shown as "Already added".
  final Set<int> excludedFundIds;

  const DonateFundStep({
    super.key,
    required this.org,
    required this.onPicked,
    required this.onUnavailable,
    this.selectedFundId,
    this.subtitle = 'Tap one and we’ll go on to the amount.',
    this.excludedFundIds = const {},
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(charityOrganizationProfileProvider(org.id));
    final reporting = ref.watch(primaryCurrencyProvider).toUpperCase();
    final funds = [...org.funds]
      ..sort((a, b) => (b.chargesEnabled ? 1 : 0) - (a.chargesEnabled ? 1 : 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CreateHeading(title: 'Which fund?', subtitle: subtitle),
        const SizedBox(height: 18),
        MasjidHero(
          org: org,
          profile: profile.value,
          profileLoading: profile.isLoading && !profile.hasValue,
        ),
        if (org.taxReceipts != null) ...[
          const SizedBox(height: 12),
          TaxReceiptBadge.full(info: org.taxReceipts, charityName: org.name),
        ],
        const SizedBox(height: 22),
        DonateSectionLabel(
          funds.length == 1 ? 'Fund' : 'Funds · ${funds.length}',
        ),
        const SizedBox(height: 10),
        if (funds.isEmpty)
          const CreateNote(
            text:
                'This masjid hasn’t added any funds yet. Pick another, or check back soon.',
          )
        else
          for (final fund in funds) ...[
            FundCard(
              key: ValueKey('fund-${fund.id}'),
              fund: fund,
              selected: fund.id == selectedFundId,
              currencyNote: fund.currency.toUpperCase() == reporting
                  ? null
                  : 'In ${fund.currency.toUpperCase()}',
              unavailableNote: excludedFundIds.contains(fund.id)
                  ? 'Already added'
                  : null,
              onTap: () =>
                  fund.chargesEnabled && !excludedFundIds.contains(fund.id)
                  ? onPicked(fund)
                  : onUnavailable(fund),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}
