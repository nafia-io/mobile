import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import '../config/theme.dart';
import '../models/charity_organization.dart';
import '../providers/charity_organizations_provider.dart';
import '../providers/donation_provider.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../utils/currency_format.dart';
import '../widgets/donations/donations_widgets.dart';
import '../widgets/transaction_skeletons.dart';
import 'donation_success_screen.dart';

const _kPhaseLabels = ['Masjid', 'Fund', 'Amount', 'Payment'];
const _kFeeRate = 0.035;

class MasjidSelectionScreen extends ConsumerStatefulWidget {
  const MasjidSelectionScreen({super.key});

  @override
  ConsumerState<MasjidSelectionScreen> createState() => _MasjidSelectionScreenState();
}

class _MasjidSelectionScreenState extends ConsumerState<MasjidSelectionScreen> {
  final _pageController = PageController();
  final _searchController = TextEditingController();
  final _amountController = TextEditingController();
  final _amountFocusNode = FocusNode();
  Timer? _debounce;
  int _phase = 0;

  CharityOrganization? _selectedOrg;
  CharityFund? _selectedFund;

  bool _isRecurring = false;
  String _recurringInterval = 'weekly'; // 'weekly' | 'monthly'
  int _weeklyDay = 1; // 1=Mon … 7=Sun
  String _monthlyTiming = 'beginning'; // 'beginning' | 'end'

  bool _submitting = false;
  bool _coverFee = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(charityOrganizationsProvider.notifier).fetch();
      ref.read(charityOrganizationsProvider.notifier).requestLocation();
      // Payment methods are only needed once the user reaches the Payment
      // step — loaded on demand there (see _goToPhase), not up front.
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _amountController.dispose();
    _amountFocusNode.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      ref.read(charityOrganizationsProvider.notifier).fetch(search: value);
    });
  }

  void _goToPhase(int phase) {
    if (phase < 0 || phase > 3 || phase == _phase) return;
    setState(() => _phase = phase);
    _pageController.animateToPage(
      phase,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    // Load on demand when the Payment step is actually reached; cached for
    // the app session by the provider, so re-entering this step later (or
    // reopening this flow) doesn't refetch unless a card was just added.
    if (phase == 3) {
      ref.read(donationProvider.notifier).checkPaymentStatus();
    }
  }

  void _selectOrgAndContinue(CharityOrganization org) {
    setState(() {
      _selectedOrg = org;
      _selectedFund = null;
    });
    _goToPhase(1);
  }

  void _selectFundAndContinue(CharityFund fund) {
    setState(() => _selectedFund = fund);
    _goToPhase(2);
  }

  bool get _canContinueFromAmountPhase {
    final dollars = double.tryParse(_amountController.text);
    return dollars != null && dollars > 0;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phase == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goToPhase(_phase - 1);
      },
      child: Scaffold(
        backgroundColor: context.nc.scaffold,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: context.nc.textPrimary),
            onPressed: () => _phase == 0 ? Navigator.of(context).maybePop() : _goToPhase(_phase - 1),
          ),
          title: Text(
            'Donate',
            style: TextStyle(color: context.nc.textPrimary, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: _DonationStepIndicator(
                  currentPhase: _phase,
                  onTapPhase: (i) => i <= _phase ? _goToPhase(i) : null,
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildMasjidPhase(context),
                    _buildFundPhase(context),
                    _buildAmountPhase(context),
                    _buildPaymentPhase(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Phase 1: Masjid ────────────────────────────────────────────────────────

  Widget _buildMasjidPhase(BuildContext context) {
    final state = ref.watch(charityOrganizationsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select a masjid to donate to',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.nc.textSecondary),
              ),
              const SizedBox(height: 14),
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: context.nc.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: context.nc.border),
                  boxShadow: NafiaShadows.card,
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  style: TextStyle(fontSize: 14, color: context.nc.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Search by name, city, or zip...',
                    hintStyle: TextStyle(fontSize: 14, color: context.nc.textMuted),
                    prefixIcon: Icon(Icons.search_rounded, color: context.nc.textMuted, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                            child: Icon(Icons.close_rounded, color: context.nc.textMuted, size: 18),
                          )
                        : null,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                ),
              ),
              if (state.locationStatus != null && state.locationStatus != LocationPermissionResult.granted) ...[
                const SizedBox(height: 12),
                _LocationBanner(
                  status: state.locationStatus!,
                  onEnable: () => ref.read(charityOrganizationsProvider.notifier).requestLocation(),
                ),
              ],
            ],
          ),
        ),
        Expanded(child: _buildMasjidList(context, state)),
      ],
    );
  }

  Widget _buildMasjidList(BuildContext context, CharityOrganizationsState state) {
    if (state.isLoading && state.orgs.isEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        itemCount: 6,
        itemBuilder: (_, __) => const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: TransactionSkeleton(),
        ),
      );
    }

    if (state.orgs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            state.error != null ? 'Something went wrong. Pull to refresh.' : 'No masjids found',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.nc.textMuted, fontSize: 14),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(charityOrganizationsProvider.notifier).fetch(),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        itemCount: state.orgs.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _MasjidCard(
          org: state.orgs[i],
          onTap: () => _selectOrgAndContinue(state.orgs[i]),
        ),
      ),
    );
  }

  // ── Phase 2: Fund ────────────────────────────────────────────────────────

  Widget _buildFundPhase(BuildContext context) {
    final org = _selectedOrg;
    // Funds ready to accept donations surface first; not-yet-connected funds
    // sink to the bottom rather than being hidden outright, so donors still
    // see the masjid's full list of causes.
    final funds = [...org?.funds ?? const <CharityFund>[]]
      ..sort((a, b) => (b.chargesEnabled ? 1 : 0) - (a.chargesEnabled ? 1 : 0));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (org != null)
            ContextPill(icon: Icons.mosque_rounded, label: org.name, onTap: () => _goToPhase(0)),
          const SizedBox(height: 14),
          Text(
            'Where should it go?',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.nc.textPrimary, letterSpacing: -0.6),
          ),
          const SizedBox(height: 4),
          Text('Choose the fund that matters most to you', style: TextStyle(fontSize: 14, color: context.nc.textSecondary)),
          const SizedBox(height: 18),
          if (funds.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: context.nc.surface, borderRadius: BorderRadius.circular(14), boxShadow: NafiaShadows.card),
              child: Text('No funds are configured for this masjid yet.', style: TextStyle(fontSize: 13, color: context.nc.textMuted)),
            )
          else
            ...funds.map((fund) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _FundTile(
                    fund: fund,
                    selected: _selectedFund?.id == fund.id,
                    onTap: () => _selectFundAndContinue(fund),
                    onUnavailableTap: _showFundUnavailable,
                  ),
                )),
        ],
      ),
    );
  }

  // ── Phase 3: Amount + Frequency ─────────────────────────────────────────

  Widget _buildAmountPhase(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (_selectedOrg != null) ContextPill(icon: Icons.mosque_rounded, label: _selectedOrg!.name, onTap: () => _goToPhase(0)),
                    if (_selectedFund != null) ContextPill(icon: _selectedFund!.icon, label: _selectedFund!.label, onTap: () => _goToPhase(1)),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Your donation', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.nc.textPrimary, letterSpacing: -0.6)),
                const SizedBox(height: 4),
                Text('Every amount makes a difference', style: TextStyle(fontSize: 14, color: context.nc.textSecondary)),
                const SizedBox(height: 20),
                _buildAmountHero(context),
                const SizedBox(height: 14),
                Row(
                  children: [5, 10, 20, 50, 100].map((amt) {
                    final isSelected = _amountController.text == amt.toString();
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: GestureDetector(
                          onTap: () => setState(() => _amountController.text = amt.toString()),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: isSelected ? context.nc.brandLight : context.nc.surface,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: NafiaShadows.card,
                              border: Border.all(color: isSelected ? NafiaColors.brand : Colors.transparent, width: 1.5),
                            ),
                            child: Center(
                              child: Text(
                                '${currencySymbolFor(_selectedFund?.currency ?? 'usd')}$amt',
                                style: NafiaNumberText.style(fontSize: 15, fontWeight: FontWeight.w600, color: isSelected ? NafiaColors.brand : context.nc.textSecondary),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 26),
                Text(
                  'How often?',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: context.nc.textPrimary),
                ),
                const SizedBox(height: 2),
                Text('Give once, or set up a recurring donation', style: TextStyle(fontSize: 13, color: context.nc.textSecondary)),
                const SizedBox(height: 12),
                FrequencyToggle(
                  isRecurring: _isRecurring,
                  onChanged: (recurring) => setState(() => _isRecurring = recurring),
                ),
                if (_isRecurring) ..._buildRecurringOptions(context),
                const SizedBox(height: 16),
                _buildInspirationCard(context),
              ],
            ),
          ),
        ),
        _buildContinueBar(context),
      ],
    );
  }

  Widget _buildAmountHero(BuildContext context) {
    final hasValue = _amountController.text.isNotEmpty && double.tryParse(_amountController.text) != null && double.parse(_amountController.text) > 0;
    final currency = _selectedFund?.currency ?? 'usd';
    return GestureDetector(
      onTap: () => FocusScope.of(context).requestFocus(_amountFocusNode),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 26),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: NafiaShadows.card,
          border: Border.all(color: hasValue ? NafiaColors.brand.withValues(alpha: 0.35) : context.nc.border, width: hasValue ? 1.5 : 1.0),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    currencySymbolFor(currency),
                    style: NafiaNumberText.style(fontSize: 30, fontWeight: FontWeight.w600, color: hasValue ? NafiaColors.brand : context.nc.textMuted),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: IntrinsicWidth(
                    child: TextField(
                      controller: _amountController,
                      focusNode: _amountFocusNode,
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                      onChanged: (_) => setState(() {}),
                      style: NafiaNumberText.style(fontSize: 54, fontWeight: FontWeight.w600, color: context.nc.textPrimary, letterSpacing: -1.4, height: 1.1),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        hintText: '0',
                        hintStyle: NafiaNumberText.style(fontSize: 54, fontWeight: FontWeight.w600, color: context.nc.textMuted, height: 1.1),
                        contentPadding: EdgeInsets.zero,
                        isDense: true,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(currency.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: context.nc.textMuted, letterSpacing: 1.4)),
          ],
        ),
      ),
    );
  }

  Widget _buildInspirationCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
        border: Border.all(color: context.nc.border),
      ),
      child: Column(
        children: [
          Text(
            'مَا نَقَصَتْ صَدَقَةٌ مِنْ مَالٍ',
            textDirection: TextDirection.rtl,
            style: NafiaArabicText.style(fontSize: 19, color: NafiaColors.brand, height: 1.4),
          ),
          const SizedBox(height: 8),
          Text(
            '"Charity does not decrease wealth."',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: context.nc.textSecondary, height: 1.5),
          ),
          const SizedBox(height: 4),
          Text(
            '— Prophet Muhammad ﷺ, Sahih Muslim',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: context.nc.textMuted),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildRecurringOptions(BuildContext context) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return [
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: context.nc.surface, borderRadius: BorderRadius.circular(14), boxShadow: NafiaShadows.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SlidingSegmentedControl(
              labels: const ['Weekly', 'Monthly'],
              selectedIndex: _recurringInterval == 'weekly' ? 0 : 1,
              onChanged: (i) => setState(() => _recurringInterval = i == 0 ? 'weekly' : 'monthly'),
              height: 46,
              fontSize: 13,
            ),
            const SizedBox(height: 14),
            if (_recurringInterval == 'weekly') ...[
              Text('Which day?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.nc.textMuted)),
              const SizedBox(height: 8),
              SlidingSegmentedControl(
                labels: days,
                selectedIndex: _weeklyDay - 1,
                onChanged: (i) => setState(() => _weeklyDay = i + 1),
                height: 44,
                fontSize: 11.5,
              ),
            ] else ...[
              Text('When in the month?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.nc.textMuted)),
              const SizedBox(height: 8),
              SlidingSegmentedControl(
                labels: const ['Beginning', 'End'],
                icons: const [Icons.first_page_rounded, Icons.last_page_rounded],
                selectedIndex: _monthlyTiming == 'beginning' ? 0 : 1,
                onChanged: (i) => setState(() => _monthlyTiming = i == 0 ? 'beginning' : 'end'),
                height: 44,
                fontSize: 13,
              ),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _buildContinueBar(BuildContext context) {
    final canContinue = _canContinueFromAmountPhase;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: BoxDecoration(color: context.nc.scaffold, border: Border(top: BorderSide(color: context.nc.border, width: 0.5))),
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: canContinue ? 1.0 : 0.45,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: canContinue ? NafiaGradients.brand : null,
                color: canContinue ? null : context.nc.border,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: canContinue ? () => _goToPhase(3) : null,
                  child: Center(
                    child: Text(
                      'Continue',
                      style: TextStyle(color: canContinue ? Colors.white : context.nc.textMuted, fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Phase 3: Payment ────────────────────────────────────────────────────────

  Widget _buildPaymentPhase(BuildContext context) {
    final donationState = ref.watch(donationProvider);
    final dollars = double.tryParse(_amountController.text) ?? 0;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (_selectedOrg != null) ContextPill(icon: Icons.mosque_rounded, label: _selectedOrg!.name, onTap: () => _goToPhase(0)),
                    if (_selectedFund != null) ContextPill(icon: _selectedFund!.icon, label: _selectedFund!.label, onTap: () => _goToPhase(1)),
                    ContextPill(
                      icon: _isRecurring ? Icons.autorenew_rounded : Icons.bolt_rounded,
                      label: '${_formattedDollars(dollars)} · ${_isRecurring ? 'Recurring' : 'One-time'}',
                      onTap: () => _goToPhase(2),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Payment', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.nc.textPrimary, letterSpacing: -0.6)),
                const SizedBox(height: 4),
                Text(
                  _isRecurring ? '${_formattedDollars(dollars)} · ${_recurringSummary()}' : '${_formattedDollars(dollars)} one-time',
                  style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
                ),
                const SizedBox(height: 20),
                Text('Payment Method', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.nc.textSecondary)),
                const SizedBox(height: 10),
                if (donationState.isLoading && !donationState.paymentStatusChecked)
                  const Column(
                    children: [
                      _PaymentMethodSkeleton(),
                      SizedBox(height: 8),
                      _PaymentMethodSkeleton(),
                    ],
                  )
                else if (donationState.paymentMethods.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: context.nc.surface, borderRadius: BorderRadius.circular(14), boxShadow: NafiaShadows.card),
                    child: Text('No payment methods on file.', style: TextStyle(fontSize: 13, color: context.nc.textMuted)),
                  )
                else
                  Container(
                    decoration: BoxDecoration(color: context.nc.surface, borderRadius: BorderRadius.circular(16), boxShadow: NafiaShadows.card),
                    clipBehavior: Clip.hardEdge,
                    child: Column(
                      children: donationState.paymentMethods.map((pm) {
                        final selected = pm.paymentMethodId == donationState.selectedPaymentMethodId;
                        return GestureDetector(
                          onTap: () => ref.read(donationProvider.notifier).selectPaymentMethod(pm.paymentMethodId),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            color: selected ? context.nc.brandLight : context.nc.surface,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 28,
                                  decoration: BoxDecoration(color: selected ? NafiaColors.brand : context.nc.muted, borderRadius: BorderRadius.circular(6)),
                                  child: const Center(child: Text('💳', style: TextStyle(fontSize: 15))),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${pm.brandLabel}  ••••  ${pm.last4}',
                                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: selected ? NafiaColors.brand : context.nc.textPrimary),
                                      ),
                                      Text('Exp ${pm.expMonth.toString().padLeft(2, '0')}/${pm.expYear}', style: TextStyle(fontSize: 11, color: context.nc.textMuted)),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  const Icon(Icons.check_circle_rounded, color: NafiaColors.brand, size: 18)
                                else
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.fromBorderSide(BorderSide(color: context.nc.border, width: 1.5)))),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: _submitting ? null : _showAddCardSheet,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: context.nc.brandLight,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: NafiaColors.brand.withValues(alpha: 0.4), width: 1.4),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.add_circle_rounded, size: 19, color: NafiaColors.brand),
                        const SizedBox(width: 7),
                        const Text('Add New Card', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: NafiaColors.brand)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                GestureDetector(
                  onTap: () => setState(() => _coverFee = !_coverFee),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _coverFee ? context.nc.brandLight : context.nc.surface,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: NafiaShadows.card,
                      border: Border.all(color: _coverFee ? NafiaColors.brand : context.nc.border, width: _coverFee ? 1.4 : 1.0),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 22,
                          height: 22,
                          margin: const EdgeInsets.only(top: 1),
                          decoration: BoxDecoration(
                            color: _coverFee ? NafiaColors.brand : context.nc.muted,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: _coverFee ? NafiaColors.brand : context.nc.border, width: 1.5),
                          ),
                          child: _coverFee ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              style: TextStyle(fontSize: 13.5, color: context.nc.textSecondary, height: 1.4),
                              children: [
                                const TextSpan(text: 'Cover the 3.5% transaction fee — so '),
                                TextSpan(
                                  text: _selectedOrg?.name ?? 'the masjid',
                                  style: TextStyle(fontWeight: FontWeight.w800, color: context.nc.textPrimary),
                                ),
                                const TextSpan(text: ' receives 100% of your donation'),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    children: [
                      _SummaryRow(label: 'Donation', value: _donationCents, currency: _selectedFund?.currency ?? 'usd'),
                      Divider(height: 1, color: context.nc.border),
                      _SummaryRow(label: 'Total', value: _totalCents, currency: _selectedFund?.currency ?? 'usd', emphasized: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _buildSubmitBar(context, donationState),
      ],
    );
  }

  String _formattedDollars(double dollars) =>
      formatMinorUnits((dollars * 100).round(), _selectedFund?.currency ?? 'usd');

  String _recurringSummary() {
    if (_recurringInterval == 'weekly') {
      const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
      return 'Every ${days[_weeklyDay - 1]}';
    }
    return _monthlyTiming == 'beginning' ? 'Monthly · 1st' : 'Monthly · Last day';
  }

  Widget _buildSubmitBar(BuildContext context, DonationState donationState) {
    final canSubmit = donationState.selectedPaymentMethodId != null && !_submitting;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: BoxDecoration(color: context.nc.scaffold, border: Border(top: BorderSide(color: context.nc.border, width: 0.5))),
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: canSubmit ? 1.0 : 0.45,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: canSubmit ? NafiaGradients.brand : null,
                color: canSubmit ? null : context.nc.border,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: canSubmit ? _submitWithSelectedMethod : null,
                  child: Center(
                    child: _submitting
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                        : Text(
                            _isRecurring ? 'Set Up Donation' : 'Donate',
                            style: TextStyle(color: canSubmit ? Colors.white : context.nc.textMuted, fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  int get _donationCents => ((double.tryParse(_amountController.text) ?? 0) * 100).round();
  int get _feeCents => _coverFee ? (_donationCents * _kFeeRate).round() : 0;
  int get _totalCents => _donationCents + _feeCents;

  Future<void> _submitWithSelectedMethod() async {
    setState(() => _submitting = true);
    final notifier = ref.read(donationProvider.notifier);
    final ok = _isRecurring
        ? await notifier.createRecurring(
            amountCents: _totalCents,
            interval: _recurringInterval,
            weeklyDay: _recurringInterval == 'weekly' ? _weeklyDay : null,
            monthlyTiming: _recurringInterval == 'monthly' ? _monthlyTiming : null,
            masjidName: _selectedOrg?.name ?? '',
            fundName: _selectedFund?.label ?? '',
            charityOrganizationId: _selectedOrg?.id,
            fundId: _selectedFund?.id,
          )
        : await notifier.donate(
            amountCents: _totalCents,
            charityOrganizationId: _selectedOrg?.id,
            fundId: _selectedFund?.id,
            fundLabel: _selectedFund?.label,
          );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      _showSuccessAndClose();
    } else {
      _showError(ref.read(donationProvider).error ?? 'Something went wrong');
    }
  }

  /// Presents a clear "add a card, choose whether to save it" bottom sheet,
  /// then routes to the matching Stripe flow. Recurring donations force
  /// saving — there's nowhere for a future charge to reuse an unsaved card.
  Future<void> _showAddCardSheet() async {
    var save = true;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final effectiveSave = _isRecurring || save;
          return Container(
            decoration: BoxDecoration(
              color: context.nc.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.paddingOf(sheetCtx).bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: context.nc.border, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: context.nc.brandLight, borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.credit_card_rounded, color: NafiaColors.brand, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add a Card',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: context.nc.textPrimary, letterSpacing: -0.3),
                          ),
                          Text('Enter your card details to donate', style: TextStyle(fontSize: 13, color: context.nc.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.nc.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: context.nc.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Save for future donations', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.nc.textPrimary)),
                            const SizedBox(height: 2),
                            Text(
                              _isRecurring ? 'Required for recurring donations' : 'Turn off to use this card just once',
                              style: TextStyle(fontSize: 12, color: context.nc.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // A disabled Switch fades to near-invisible against light
                      // backgrounds — show a clear "Required" badge instead of
                      // a washed-out toggle when recurring forces it on.
                      if (_isRecurring)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: context.nc.brandLight, borderRadius: BorderRadius.circular(8)),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_rounded, size: 13, color: NafiaColors.brand),
                              SizedBox(width: 4),
                              Text('Required', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: NafiaColors.brand)),
                            ],
                          ),
                        )
                      else
                        Switch(
                          value: effectiveSave,
                          onChanged: (v) => setSheetState(() => save = v),
                          activeThumbColor: Colors.white,
                          activeTrackColor: NafiaColors.brand,
                          inactiveThumbColor: Colors.white,
                          inactiveTrackColor: context.nc.border,
                          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: NafiaGradients.brand, borderRadius: BorderRadius.circular(16)),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          if (effectiveSave) {
                            _addNewCard();
                          } else {
                            _payOnceWithoutSaving();
                          }
                        },
                        child: const Center(
                          child: Text('Continue', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _addNewCard() async {
    setState(() => _submitting = true);
    try {
      final session = await ApiService.setupStripePayment();
      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          setupIntentClientSecret: session.setupIntentClientSecret,
          merchantDisplayName: 'Nafia',
          returnURL: 'nafia://stripe-redirect',
          style: ThemeMode.system,
        ),
      );
      await Stripe.instance.presentPaymentSheet();
      final ok = await ref.read(donationProvider.notifier).confirmSetup(session.setupIntentId);
      if (!mounted) return;
      if (!ok) {
        _showError(ref.read(donationProvider).error ?? 'Could not save card');
      }
    } on StripeException catch (e) {
      if (e.error.code != FailureCode.Canceled && mounted) {
        _showError(e.error.localizedMessage ?? 'Card setup failed');
      }
    } catch (e) {
      if (mounted) _showError('Setup error: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Charges a freshly-entered card once, without saving it to the account.
  Future<void> _payOnceWithoutSaving() async {
    setState(() => _submitting = true);
    try {
      final session = await ref.read(donationProvider.notifier).createPaymentIntent(
            amountCents: _totalCents,
            charityOrganizationId: _selectedOrg?.id,
            fundId: _selectedFund?.id,
            fundLabel: _selectedFund?.label,
            savePaymentMethod: false,
          );
      if (session == null) {
        if (mounted) _showError(ref.read(donationProvider).error ?? 'Could not start payment');
        return;
      }
      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          paymentIntentClientSecret: session.paymentIntentClientSecret,
          merchantDisplayName: 'Nafia',
          returnURL: 'nafia://stripe-redirect',
          style: ThemeMode.system,
        ),
      );
      await Stripe.instance.presentPaymentSheet();
      final ok = await ref.read(donationProvider.notifier).confirmPaymentIntent(session.paymentIntentId, cardWasSaved: false);
      if (!mounted) return;
      if (ok) {
        _showSuccessAndClose();
      } else {
        _showError(ref.read(donationProvider).error ?? 'Could not confirm payment');
      }
    } on StripeException catch (e) {
      if (e.error.code != FailureCode.Canceled && mounted) {
        _showError(e.error.localizedMessage ?? 'Payment failed');
      }
    } catch (e) {
      if (mounted) _showError('Payment error: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSuccessAndClose() {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, animation, __) => FadeTransition(
          opacity: animation,
          child: DonationSuccessScreen(
            masjidName: _selectedOrg?.name ?? 'the masjid',
            fundLabel: _selectedFund?.label ?? 'General Fund',
            amountCents: _donationCents,
            currency: _selectedFund?.currency ?? 'usd',
            isRecurring: _isRecurring,
            recurringSummary: _isRecurring ? _recurringSummary() : null,
            onDone: () {
              final nav = Navigator.of(context, rootNavigator: true);
              nav.pop(); // success screen
              nav.pop(); // the donation flow itself, back to Deen
            },
          ),
        ),
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: NafiaColors.negative),
    );
  }

  void _showFundUnavailable() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("This fund isn't set up to receive donations yet — try another, or check back soon."),
        backgroundColor: NafiaColors.warning,
      ),
    );
  }
}

// ── Step indicator ─────────────────────────────────────────────────────────

const _kCircleSlot = 30.0; // fixed slot the circle animates within, so its center never shifts
const _kLineHeight = 2.0;

class _DonationStepIndicator extends StatelessWidget {
  final int currentPhase;
  final ValueChanged<int> onTapPhase;

  const _DonationStepIndicator({required this.currentPhase, required this.onTapPhase});

  @override
  Widget build(BuildContext context) {
    return Row(
      // Top-aligned so every item (circle column or connector line) can position
      // its own focal point at the same fixed y-offset from the row's top,
      // independent of the row's overall height (driven by the label text).
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(_kPhaseLabels.length * 2 - 1, (i) {
        if (i.isOdd) {
          final filled = (i ~/ 2) < currentPhase;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: _kCircleSlot / 2 - _kLineHeight / 2),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _AnimatedProgressLine(filled: filled),
              ),
            ),
          );
        }
        final step = i ~/ 2;
        final isDone = step < currentPhase;
        final isCurrent = step == currentPhase;
        final isReachable = step <= currentPhase;
        return GestureDetector(
          onTap: isReachable ? () => onTapPhase(step) : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: _kCircleSlot,
                height: _kCircleSlot,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    width: isCurrent ? _kCircleSlot : 26,
                    height: isCurrent ? _kCircleSlot : 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (isDone || isCurrent) ? NafiaColors.brand : context.nc.muted,
                      boxShadow: isCurrent
                          ? [BoxShadow(color: NafiaColors.brand.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 2))]
                          : null,
                    ),
                    child: Center(
                      child: isDone
                          ? const Icon(Icons.check_rounded, color: Colors.white, size: 16)
                          : Text(
                              '${step + 1}',
                              style: NafiaNumberText.style(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isCurrent ? Colors.white : context.nc.textMuted,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _kPhaseLabels[step],
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                  color: isCurrent ? context.nc.textPrimary : context.nc.textMuted,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

/// A connector line that visibly grows/shrinks its brand-colored fill from one
/// end as [filled] flips, instead of snapping color — the "line animating
/// between steps" effect.
class _AnimatedProgressLine extends StatelessWidget {
  final bool filled;

  const _AnimatedProgressLine({required this.filled});

  @override
  Widget build(BuildContext context) {
    // `Positioned` children don't count toward a Stack's own size, so with the
    // fill as the *only* non-positioned child, the Stack (and thus the
    // background track) would collapse to the fill's own size — often zero.
    // DecoratedBox-with-child + Align sidesteps that: the background is sized
    // by the tight constraints flowing down from the outer SizedBox, always
    // full width, and the fill is positioned inside it independently.
    return SizedBox(
      height: _kLineHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(color: context.nc.border),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: filled ? 1 : 0),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: t,
              heightFactor: 1,
              child: DecoratedBox(decoration: BoxDecoration(color: NafiaColors.brand)),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Payment method skeleton ──────────────────────────────────────────────────

class _PaymentMethodSkeleton extends StatefulWidget {
  const _PaymentMethodSkeleton();

  @override
  State<_PaymentMethodSkeleton> createState() => _PaymentMethodSkeletonState();
}

class _PaymentMethodSkeletonState extends State<_PaymentMethodSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (context, _) => Opacity(
          opacity: _opacity.value,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: context.nc.surface, borderRadius: BorderRadius.circular(16), boxShadow: NafiaShadows.card),
            child: Row(
              children: [
                Container(width: 42, height: 28, decoration: BoxDecoration(color: context.nc.borderLight, borderRadius: BorderRadius.circular(6))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(height: 13, width: 140, decoration: BoxDecoration(color: context.nc.borderLight, borderRadius: BorderRadius.circular(6))),
                      const SizedBox(height: 8),
                      Container(height: 11, width: 80, decoration: BoxDecoration(color: context.nc.borderLight, borderRadius: BorderRadius.circular(6))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Donation/total summary row ──────────────────────────────────────────────

class _SummaryRow extends StatelessWidget {
  final String label;
  final int value; // cents
  final String currency;
  final bool emphasized;

  const _SummaryRow({required this.label, required this.value, required this.currency, this.emphasized = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: emphasized ? 15 : 13.5,
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
              color: emphasized ? context.nc.textPrimary : context.nc.textSecondary,
            ),
          ),
          Text(
            formatMinorUnits(value, currency),
            style: NafiaNumberText.style(
              fontSize: emphasized ? 19 : 15,
              fontWeight: FontWeight.w600,
              color: emphasized ? NafiaColors.brand : context.nc.textPrimary,
              letterSpacing: emphasized ? 0.3 : 0,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Location banner ────────────────────────────────────────────────────────

class _LocationBanner extends StatelessWidget {
  final LocationPermissionResult status;
  final VoidCallback onEnable;

  const _LocationBanner({required this.status, required this.onEnable});

  @override
  Widget build(BuildContext context) {
    final (String? message, String? actionLabel, VoidCallback? onTap) = switch (status) {
      LocationPermissionResult.deniedCanRetry => (
          'Enable location to see distances to nearby masjids',
          'Enable',
          onEnable,
        ),
      LocationPermissionResult.deniedForever => (
          'Location access is off. Turn it on in Settings to see distances.',
          'Open Settings',
          () { LocationService.openAppSettings(); },
        ),
      LocationPermissionResult.serviceDisabled => (
          'Turn on Location Services to see distances.',
          'Open Settings',
          () { LocationService.openLocationSettings(); },
        ),
      LocationPermissionResult.granted => (null, null, null),
    };

    if (message == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.location_on_outlined, size: 16, color: context.nc.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(fontSize: 12, color: context.nc.textSecondary, height: 1.4)),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onTap,
            child: Text(actionLabel!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: NafiaColors.brand)),
          ),
        ],
      ),
    );
  }
}

// ── Masjid card ─────────────────────────────────────────────────────────────

class _MasjidCard extends StatelessWidget {
  final CharityOrganization org;
  final VoidCallback onTap;

  const _MasjidCard({required this.org, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.nc.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: context.nc.brandLight,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: org.logoUrl != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: CachedNetworkImage(
                          imageUrl: org.logoUrl!,
                          width: 46,
                          height: 46,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => const Icon(
                            Icons.mosque_rounded,
                            color: NafiaColors.brand,
                            size: 20,
                          ),
                        ),
                      )
                    : const Icon(Icons.mosque_rounded, color: NafiaColors.brand, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      org.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      org.locationLabel,
                      style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                    ),
                  ],
                ),
              ),
              if (org.distanceLabel != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.nc.brandLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    org.distanceLabel!,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.brand,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Fund tile ───────────────────────────────────────────────────────────────

class _FundTile extends StatelessWidget {
  final CharityFund fund;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onUnavailableTap;

  const _FundTile({
    required this.fund,
    required this.selected,
    required this.onTap,
    required this.onUnavailableTap,
  });

  @override
  Widget build(BuildContext context) {
    final available = fund.chargesEnabled;
    return GestureDetector(
      onTap: available ? onTap : onUnavailableTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 220),
        opacity: available ? 1.0 : 0.55,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? context.nc.brandLight : context.nc.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: NafiaShadows.card,
            border: Border.all(color: selected ? NafiaColors.brand : context.nc.border, width: selected ? 1.5 : 1.0),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected ? NafiaColors.brand : context.nc.muted,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(fund.icon, size: 20, color: selected ? Colors.white : context.nc.textMuted),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fund.label,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: selected ? NafiaColors.brand : context.nc.textPrimary),
                    ),
                    Text(
                      fund.description,
                      style: TextStyle(fontSize: 12, color: selected ? NafiaColors.brand.withValues(alpha: 0.7) : context.nc.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (available)
                Icon(Icons.chevron_right_rounded, color: selected ? NafiaColors.brand : context.nc.textMuted, size: 20)
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: NafiaColors.warningSurface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Coming soon',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: NafiaColors.warning),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
