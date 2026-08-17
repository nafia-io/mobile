import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/theme.dart';
import '../../models/donation.dart';

// ── Setup view (first time) ───────────────────────────────────────────────────
class SetupView extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onSetup;

  const SetupView({super.key, required this.isLoading, required this.onSetup});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: NafiaGradients.brand,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.credit_card_rounded,
              color: Colors.white,
              size: 36,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Set Up Payment',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Add a payment method once and donate anytime — securely processed by Stripe.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: context.nc.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 36),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: NafiaGradients.brand,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: NafiaColors.brand.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: isLoading ? null : onSetup,
                  child: Center(
                    child: isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Text(
                            'Add Payment Method',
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
        ],
      ),
    );
  }
}

// ── Donate view (payment method already set up) ───────────────────────────────
class DonateView extends StatefulWidget {
  final TextEditingController amountController;
  final bool isLoading;
  final List<SavedPaymentMethod> paymentMethods;
  final String? selectedPaymentMethodId;
  final ValueChanged<String> onSelectPaymentMethod;
  final VoidCallback onDonate;
  final Future<void> Function(
    String interval,
    int? weeklyDay,
    String? monthlyTiming,
    String masjidName,
    String fundName,
  ) onCreateRecurring;
  final VoidCallback onAddPaymentMethod;

  const DonateView({
    super.key,
    required this.amountController,
    required this.isLoading,
    required this.paymentMethods,
    required this.selectedPaymentMethodId,
    required this.onSelectPaymentMethod,
    required this.onDonate,
    required this.onCreateRecurring,
    required this.onAddPaymentMethod,
  });

  @override
  State<DonateView> createState() => DonateViewState();
}

class DonateViewState extends State<DonateView> {
  final _pageController = PageController();
  final _searchController = TextEditingController();
  int _step = 0;
  int _selectedMasjid = -1;
  int _selectedFund = -1;
  String _searchQuery = '';

  // Frequency
  bool _isRecurring = false;
  String _recurringInterval = 'weekly'; // 'weekly' | 'monthly'
  int _weeklyDay = 1; // 1=Mon … 7=Sun
  String _monthlyTiming = 'beginning'; // 'beginning' | 'end'

  static const _allMasjids = [
    _Masjid('ISNA — Islamic Society of N.A.', 'Plainfield, IN', 1.2),
    _Masjid('MCA — Muslim Community Assoc.', 'Santa Clara, CA', 3.7),
    _Masjid('Dar Al-Hijrah Islamic Center', 'Falls Church, VA', 5.1),
    _Masjid('Al-Farooq Masjid', 'Atlanta, GA', 8.4),
    _Masjid('ICNA Center', 'Jamaica, NY', 12.6),
    _Masjid('Masjid Al-Islam', 'Newark, NJ', 15.3),
    _Masjid('Islamic Center of America', 'Dearborn, MI', 22.1),
  ];

  static const _funds = [
    _Fund(Icons.volunteer_activism_rounded, 'Zakat', 'Support eligible needs'),
    _Fund(
      Icons.people_rounded,
      'Helping Community',
      'Support families and local outreach',
    ),
    _Fund(
      Icons.mosque_rounded,
      'Masjid Fund',
      'Masjid operations and maintenance',
    ),
  ];

  List<_Masjid> get _filteredMasjids {
    if (_searchQuery.isEmpty) return _allMasjids;
    final q = _searchQuery.toLowerCase();
    return _allMasjids
        .where(
          (m) =>
              m.name.toLowerCase().contains(q) ||
              m.city.toLowerCase().contains(q),
        )
        .toList();
  }

  bool get _canProceed {
    if (_step < 2) return true;
    final text = widget.amountController.text.replaceAll(
      RegExp(r'[^0-9.]'),
      '',
    );
    final dollars = double.tryParse(text);
    return dollars != null &&
        dollars > 0 &&
        widget.selectedPaymentMethodId != null;
  }

  void _goToStep(int step) {
    if (step < 0 || step > 2 || step == _step) return;
    setState(() => _step = step);
    _pageController.animateToPage(
      _step,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _nextStep() {
    if (_step < 2) {
      _goToStep(_step + 1);
    } else {
      if (_isRecurring) {
        widget.onCreateRecurring(
          _recurringInterval,
          _recurringInterval == 'weekly' ? _weeklyDay : null,
          _recurringInterval == 'monthly' ? _monthlyTiming : null,
          _selectedMasjid >= 0 ? _allMasjids[_selectedMasjid].name : 'General',
          _selectedFund >= 0 ? _funds[_selectedFund].label : 'General Fund',
        );
      } else {
        widget.onDonate();
      }
    }
  }

  void _prevStep() {
    if (_step > 0) {
      _goToStep(_step - 1);
    }
  }

  void _selectMasjidAndContinue(int index) {
    setState(() => _selectedMasjid = index);
    _goToStep(1);
  }

  void _selectFundAndContinue(int index) {
    setState(() => _selectedFund = index);
    _goToStep(2);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _prevStep();
      },
      child: Column(
        children: [
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildMasjidStep(),
                _buildFundStep(),
                _buildAmountStep(),
              ],
            ),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }

  // ── Step 1: Masjid ──────────────────────────────────────────────────────────
  Widget _buildMasjidStep() {
    final masjids = _filteredMasjids;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Find your Masjid',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Donate to a verified mosque near you',
                style: TextStyle(
                  fontSize: 14,
                  color: context.nc.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: context.nc.surface,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: NafiaShadows.card,
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: TextStyle(
                    fontSize: 14,
                    color: context.nc.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search by name or city...',
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: context.nc.textMuted,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: context.nc.textMuted,
                      size: 20,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            child: Icon(
                              Icons.close_rounded,
                              color: context.nc.textMuted,
                              size: 18,
                            ),
                          )
                        : null,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
          ),
        ),
        Expanded(
          child: masjids.isEmpty
              ? Center(
                  child: Text(
                    'No mosques found',
                    style: TextStyle(
                      color: context.nc.textMuted,
                      fontSize: 14,
                    ),
                  ),
                )
              : Container(
                  margin: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  decoration: BoxDecoration(
                    color: context.nc.surface,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: NafiaShadows.card,
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: masjids.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      indent: 62,
                      color: context.nc.border,
                    ),
                    itemBuilder: (_, i) {
                      final originalIndex = _allMasjids.indexOf(masjids[i]);
                      final selected = _selectedMasjid == originalIndex;
                      return GestureDetector(
                        onTap: () => _selectMasjidAndContinue(originalIndex),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          color: selected
                              ? context.nc.brandLight
                              : context.nc.surface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? NafiaColors.brand
                                      : context.nc.muted,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  Icons.mosque_rounded,
                                  size: 17,
                                  color: selected
                                      ? Colors.white
                                      : context.nc.textMuted,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      masjids[i].name,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: selected
                                            ? NafiaColors.brand
                                            : context.nc.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      masjids[i].city,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: context.nc.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? context.nc.brandLight
                                      : context.nc.muted,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${masjids[i].distanceKm.toStringAsFixed(1)} km',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: selected
                                        ? NafiaColors.brand
                                        : context.nc.textMuted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (selected)
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: NafiaColors.brand,
                                  size: 18,
                                )
                              else
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.fromBorderSide(
                                        BorderSide(
                                          color: context.nc.border,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  // ── Step 2: Fund ────────────────────────────────────────────────────────────
  Widget _buildFundStep() {
    final masjid = _selectedMasjid >= 0 ? _allMasjids[_selectedMasjid] : null;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (masjid != null)
            ContextPill(
              icon: Icons.mosque_rounded,
              label: masjid.name,
              onTap: () => _goToStep(0),
            ),
          const SizedBox(height: 14),
          Text(
            'Where should it go?',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Choose the fund that matters most to you',
            style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
          ),
          const SizedBox(height: 20),
          ...List.generate(_funds.length, (i) {
            final f = _funds[i];
            final selected = _selectedFund == i;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: () => _selectFundAndContinue(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: selected
                        ? context.nc.brandLight
                        : context.nc.surface,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: NafiaShadows.card,
                    border: Border.all(
                      color: selected ? NafiaColors.brand : context.nc.border,
                      width: selected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: selected
                              ? NafiaColors.brand
                              : context.nc.muted,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          f.icon,
                          size: 20,
                          color: selected
                              ? Colors.white
                              : context.nc.textMuted,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.label,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? NafiaColors.brand
                                    : context.nc.textPrimary,
                              ),
                            ),
                            Text(
                              f.description,
                              style: TextStyle(
                                fontSize: 12,
                                color: selected
                                    ? NafiaColors.brand.withValues(alpha: 0.7)
                                    : context.nc.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (selected)
                        const Icon(
                          Icons.check_circle_rounded,
                          color: NafiaColors.brand,
                          size: 20,
                        )
                      else
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.fromBorderSide(
                                BorderSide(
                                  color: context.nc.border,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ── Step 3: Amount ──────────────────────────────────────────────────────────
  Widget _buildAmountStep() {
    final masjid = _selectedMasjid >= 0 ? _allMasjids[_selectedMasjid] : null;
    final fund = _selectedFund >= 0 ? _funds[_selectedFund] : null;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (masjid != null || fund != null)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (masjid != null)
                  ContextPill(
                    icon: Icons.mosque_rounded,
                    label: masjid.name,
                    onTap: () => _goToStep(0),
                  ),
                if (fund != null)
                  ContextPill(
                    icon: fund.icon,
                    label: fund.label,
                    onTap: () => _goToStep(1),
                  ),
              ],
            ),
          const SizedBox(height: 14),
          Text(
            'Your donation',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Every amount makes a difference',
            style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
          ),
          const SizedBox(height: 22),
          // Quick amounts
          Row(
            children: [5, 10, 25, 50].map((amt) {
              final isSelected = widget.amountController.text == amt.toString();
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: GestureDetector(
                    onTap: () => setState(
                      () => widget.amountController.text = amt.toString(),
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? context.nc.brandLight
                            : context.nc.surface,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: NafiaShadows.card,
                        border: Border.all(
                          color: isSelected
                              ? NafiaColors.brand
                              : Colors.transparent,
                          width: 1.5,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          '\$$amt',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: isSelected
                                ? NafiaColors.brand
                                : context.nc.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          // Amount field
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
            decoration: BoxDecoration(
              color: context.nc.surface,
              borderRadius: BorderRadius.circular(14),
              boxShadow: NafiaShadows.card,
              border: Border.all(color: context.nc.border),
            ),
            child: Row(
              children: [
                Text(
                  '\$',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: context.nc.textMuted,
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: widget.amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                    ],
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: context.nc.textPrimary,
                      letterSpacing: -0.5,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: '0.00',
                      hintStyle: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textMuted,
                      ),
                      contentPadding: EdgeInsets.fromLTRB(10, 12, 0, 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          // ── Frequency ─────────────────────────────────────────────────────
          Text(
            'Frequency',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: context.nc.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          FrequencyToggle(
            isRecurring: _isRecurring,
            onChanged: (recurring) => setState(() => _isRecurring = recurring),
          ),
          // Recurring sub-options
          if (_isRecurring) ..._buildRecurringOptions(),
          const SizedBox(height: 24),
          // Payment method header
          Row(
            children: [
              Expanded(
                child: Text(
                  'Payment Method',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textSecondary,
                  ),
                ),
              ),
              GestureDetector(
                onTap: widget.onAddPaymentMethod,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: context.nc.brandLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_rounded,
                        size: 14,
                        color: NafiaColors.brand,
                      ),
                      SizedBox(width: 3),
                      Text(
                        'Add',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: NafiaColors.brand,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (widget.paymentMethods.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.nc.surface,
                borderRadius: BorderRadius.circular(14),
                boxShadow: NafiaShadows.card,
              ),
              child: Text(
                'No payment methods on file.',
                style: TextStyle(fontSize: 13, color: context.nc.textMuted),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: context.nc.surface,
                borderRadius: BorderRadius.circular(16),
                boxShadow: NafiaShadows.card,
              ),
              clipBehavior: Clip.hardEdge,
              child: Column(
                children: widget.paymentMethods.map((pm) {
                  final selected =
                      pm.paymentMethodId == widget.selectedPaymentMethodId;
                  return GestureDetector(
                    onTap: () =>
                        widget.onSelectPaymentMethod(pm.paymentMethodId),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      color: selected
                          ? context.nc.brandLight
                          : context.nc.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 28,
                            decoration: BoxDecoration(
                              color: selected
                                  ? NafiaColors.brand
                                  : context.nc.muted,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Center(
                              child: Text(
                                _cardBrandIcon(pm.brand),
                                style: const TextStyle(fontSize: 15),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${pm.brandLabel}  ••••  ${pm.last4}',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: selected
                                        ? NafiaColors.brand
                                        : context.nc.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Exp ${pm.expMonth.toString().padLeft(2, '0')}/${pm.expYear}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: context.nc.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (selected)
                            const Icon(
                              Icons.check_circle_rounded,
                              color: NafiaColors.brand,
                              size: 18,
                            )
                          else
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.fromBorderSide(
                                    BorderSide(
                                      color: context.nc.border,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  // ── Recurring sub-options ───────────────────────────────────────────────────
  String get _firstPaymentLabel {
    if (_recurringInterval == 'weekly') {
      const dayNames = [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      ];
      // Find the next occurrence of _weeklyDay (1=Mon … 7=Sun)
      final today = DateTime.now();
      // weekday: 1=Mon … 7=Sun, matches our _weeklyDay convention
      int daysUntil = (_weeklyDay - today.weekday) % 7;
      if (daysUntil == 0) daysUntil = 0; // same day = today
      final firstDate = today.add(Duration(days: daysUntil));
      final dateStr = '${_monthName(firstDate.month)} ${firstDate.day}';
      return 'First payment on $dateStr (${dayNames[_weeklyDay - 1]}), then every week.';
    } else {
      if (_monthlyTiming == 'beginning') {
        final now = DateTime.now();
        // Next 1st: if today is before the 1st (impossible) or on/after → next month
        final nextFirst = now.day == 1
            ? now
            : DateTime(now.year, now.month + 1, 1);
        return 'First payment on ${_monthName(nextFirst.month)} 1, then the 1st of every month.';
      } else {
        final now = DateTime.now();
        final lastOfThisMonth = DateTime(now.year, now.month + 1, 0);
        final target = now.day == lastOfThisMonth.day ? now : lastOfThisMonth;
        return 'First payment on ${_monthName(target.month)} ${target.day}, then the last day of every month.';
      }
    }
  }

  static String _monthName(int month) {
    const names = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return names[month];
  }

  List<Widget> _buildRecurringOptions() {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return [
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(14),
          boxShadow: NafiaShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Weekly / Monthly
            Row(
              children: [
                PillChip(
                  label: 'Weekly',
                  selected: _recurringInterval == 'weekly',
                  onTap: () => setState(() => _recurringInterval = 'weekly'),
                ),
                const SizedBox(width: 8),
                PillChip(
                  label: 'Monthly',
                  selected: _recurringInterval == 'monthly',
                  onTap: () => setState(() => _recurringInterval = 'monthly'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_recurringInterval == 'weekly') ...[
              Text(
                'Which day?',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: List.generate(7, (i) {
                  final selected = _weeklyDay == i + 1;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: GestureDetector(
                        onTap: () => setState(() => _weeklyDay = i + 1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: selected
                                ? context.nc.brandLight
                                : context.nc.muted,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? NafiaColors.brand
                                  : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              days[i],
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? NafiaColors.brand
                                    : context.nc.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ] else ...[
              Text(
                'When in the month?',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  PillChip(
                    label: 'Beginning of month',
                    icon: Icons.first_page_rounded,
                    selected: _monthlyTiming == 'beginning',
                    onTap: () => setState(() => _monthlyTiming = 'beginning'),
                  ),
                  const SizedBox(width: 8),
                  PillChip(
                    label: 'End of month',
                    icon: Icons.last_page_rounded,
                    selected: _monthlyTiming == 'end',
                    onTap: () => setState(() => _monthlyTiming = 'end'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            // First-payment note
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: context.nc.muted,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: NafiaColors.brand,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _firstPaymentLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ];
  }

  // ── Bottom bar ──────────────────────────────────────────────────────────────
  Widget _buildBottomBar() {
    final canProceed = _canProceed;
    final isLastStep = _step == 2;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
        decoration: BoxDecoration(
          color: context.nc.scaffold,
          border: Border(
            top: BorderSide(color: context.nc.border, width: 0.5),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Step progress dots
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(3, (i) {
                final active = i == _step;
                final done = i < _step;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: active ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: (active || done)
                        ? NafiaColors.brand
                        : context.nc.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            if (isLastStep)
              Row(
                children: [
                  Expanded(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: canProceed ? 1.0 : 0.45,
                      child: Container(
                        height: 56,
                        decoration: BoxDecoration(
                          gradient: canProceed ? NafiaGradients.brand : null,
                          color: canProceed ? null : context.nc.border,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: canProceed
                              ? [
                                  BoxShadow(
                                    color: NafiaColors.brand.withValues(
                                      alpha: 0.28,
                                    ),
                                    blurRadius: 14,
                                    offset: const Offset(0, 5),
                                  ),
                                ]
                              : null,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: canProceed && !widget.isLoading
                                ? _nextStep
                                : null,
                            child: Center(
                              child: widget.isLoading
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : Text(
                                      _isRecurring
                                          ? 'Set Up Donation'
                                          : 'Donate',
                                      style: TextStyle(
                                        color: canProceed
                                            ? Colors.white
                                            : context.nc.textMuted,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            else
              Text(
                'Select an option to continue',
                style: TextStyle(
                  fontSize: 12,
                  color: context.nc.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _cardBrandIcon(String brand) {
    switch (brand.toLowerCase()) {
      case 'visa':
        return '💳';
      case 'mastercard':
        return '💳';
      case 'amex':
        return '💳';
      default:
        return '💳';
    }
  }
}

// ── Frequency toggle (One-time / Recurring) ───────────────────────────────────
// Sliding-pill segmented control, matching the same mechanic as the app's tab
// switchers (see `_SubTabBar` in deen_widgets.dart): an AnimatedPositioned
// background pill slides between segments instead of each segment drawing
// its own border/fill when selected.
class FrequencyToggle extends StatelessWidget {
  final bool isRecurring;
  final ValueChanged<bool> onChanged;

  const FrequencyToggle({super.key, required this.isRecurring, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SlidingSegmentedControl(
      labels: const ['One-time', 'Recurring'],
      icons: const [Icons.bolt_rounded, Icons.autorenew_rounded],
      selectedIndex: isRecurring ? 1 : 0,
      onChanged: (i) => onChanged(i == 1),
    );
  }
}

/// Generic sliding-pill segmented control: an AnimatedPositioned background
/// pill slides between segments instead of each segment drawing its own
/// border/fill when selected — the same mechanic the app's tab switchers use
/// (see `_SubTabBar` in deen_widgets.dart), reused here for any mutually
/// exclusive choice (frequency, weekly/monthly, day-of-week, etc).
class SlidingSegmentedControl extends StatelessWidget {
  final List<String> labels;
  final List<IconData>? icons;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double height;
  final double fontSize;

  const SlidingSegmentedControl({
    super.key,
    required this.labels,
    this.icons,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 56,
    this.fontSize = 14,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / labels.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                left: selectedIndex * segmentWidth,
                top: 0,
                width: segmentWidth,
                height: constraints.maxHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.nc.surface,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: NafiaShadows.card,
                  ),
                ),
              ),
              Row(
                children: List.generate(labels.length, (i) {
                  final selected = i == selectedIndex;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: SizedBox(
                        height: constraints.maxHeight,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (icons != null) ...[
                              Icon(icons![i], size: 16, color: selected ? NafiaColors.brand : context.nc.textSecondary),
                              const SizedBox(width: 6),
                            ],
                            AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 200),
                              style: TextStyle(
                                fontSize: fontSize,
                                fontWeight: FontWeight.w700,
                                color: selected ? NafiaColors.brand : context.nc.textSecondary,
                              ),
                              child: Text(labels[i]),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ── Pill chip ──────────────────────────────────────────────────────────────────
class PillChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const PillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? context.nc.brandLight
              : context.nc.muted,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? NafiaColors.brand : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: selected ? NafiaColors.brand : context.nc.textMuted,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? NafiaColors.brand : context.nc.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Context pill ───────────────────────────────────────────────────────────────
class ContextPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const ContextPill({super.key, required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: NafiaColors.brand),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: NafiaColors.brand,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 6),
            const Icon(Icons.edit_rounded, size: 12, color: NafiaColors.brand),
          ],
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: context.nc.brandLight,
        borderRadius: BorderRadius.circular(8),
      ),
      child: onTap == null
          ? child
          : Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onTap,
                child: child,
              ),
            ),
    );
  }
}

// ── Wizard step indicator ────────────────────────────────────────────────────
// Shared by the donation ("Make a donation") and round-up setup wizards —
// numbered circle steps with animated connector lines, driven by a caller-
// supplied label list so each wizard can have its own phase names.

const _kWizardCircleSlot = 30.0; // fixed slot the circle animates within, so its center never shifts
const _kWizardLineHeight = 2.0;

class WizardStepIndicator extends StatelessWidget {
  final List<String> labels;
  final int currentPhase;
  final ValueChanged<int> onTapPhase;

  const WizardStepIndicator({
    super.key,
    required this.labels,
    required this.currentPhase,
    required this.onTapPhase,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      // Top-aligned so every item (circle column or connector line) can position
      // its own focal point at the same fixed y-offset from the row's top,
      // independent of the row's overall height (driven by the label text).
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(labels.length * 2 - 1, (i) {
        if (i.isOdd) {
          final filled = (i ~/ 2) < currentPhase;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: _kWizardCircleSlot / 2 - _kWizardLineHeight / 2),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _WizardAnimatedProgressLine(filled: filled),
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
                width: _kWizardCircleSlot,
                height: _kWizardCircleSlot,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    width: isCurrent ? _kWizardCircleSlot : 26,
                    height: isCurrent ? _kWizardCircleSlot : 26,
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
                labels[step],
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
class _WizardAnimatedProgressLine extends StatelessWidget {
  final bool filled;

  const _WizardAnimatedProgressLine({required this.filled});

  @override
  Widget build(BuildContext context) {
    // `Positioned` children don't count toward a Stack's own size, so with the
    // fill as the *only* non-positioned child, the Stack (and thus the
    // background track) would collapse to the fill's own size — often zero.
    // DecoratedBox-with-child + Align sidesteps that: the background is sized
    // by the tight constraints flowing down from the outer SizedBox, always
    // full width, and the fill is positioned inside it independently.
    return SizedBox(
      height: _kWizardLineHeight,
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

// ── Data models ───────────────────────────────────────────────────────────────
class _Masjid {
  final String name;
  final String city;
  final double distanceKm;

  const _Masjid(this.name, this.city, this.distanceKm);
}

class _Fund {
  final IconData icon;
  final String label;
  final String description;

  const _Fund(this.icon, this.label, this.description);
}
