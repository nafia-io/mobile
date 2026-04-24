import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/donation.dart';
import '../providers/donation_provider.dart';
import '../services/api_service.dart';

class DonationsScreen extends ConsumerStatefulWidget {
  const DonationsScreen({super.key});

  @override
  ConsumerState<DonationsScreen> createState() => _DonationsScreenState();
}

class _DonationsScreenState extends ConsumerState<DonationsScreen> {
  final _amountController = TextEditingController();
  bool _settingUp = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(donationProvider.notifier).checkPaymentStatus(),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _setupPaymentMethod() async {
    setState(() => _settingUp = true);
    try {
      debugPrint('[Donations] Calling setupStripePayment...');
      final session = await ApiService.setupStripePayment();
      debugPrint(
        '[Donations] Got setupIntentClientSecret: ${session.setupIntentClientSecret.substring(0, 20)}...',
      );

      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          setupIntentClientSecret: session.setupIntentClientSecret,
          merchantDisplayName: 'Nafia',
          returnURL: 'nafia://stripe-redirect',
          style: ThemeMode.system,
        ),
      );
      debugPrint('[Donations] Payment sheet initialized, presenting...');

      await Stripe.instance.presentPaymentSheet();
      debugPrint('[Donations] Payment sheet completed successfully');

      // Payment sheet succeeded — confirm with backend to save the payment method
      final ok = await ref
          .read(donationProvider.notifier)
          .confirmSetup(session.setupIntentId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok ? 'Payment method saved!' : 'Could not save payment method',
            ),
            backgroundColor: ok ? NafiaColors.positive : NafiaColors.negative,
          ),
        );
      }
    } on StripeException catch (e) {
      debugPrint(
        '[Donations] StripeException: ${e.error.code} ${e.error.message}',
      );
      if (e.error.code == FailureCode.Canceled) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.error.localizedMessage ?? 'Card setup failed'),
            backgroundColor: NafiaColors.negative,
          ),
        );
      }
    } catch (e, st) {
      debugPrint('[Donations] Error: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Setup error: $e'),
            backgroundColor: NafiaColors.negative,
            duration: const Duration(seconds: 8),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _settingUp = false);
    }
  }

  Future<void> _donate() async {
    final text = _amountController.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final dollars = double.tryParse(text);
    if (dollars == null || dollars <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Enter a valid amount')));
      return;
    }

    final amountCents = (dollars * 100).round();
    final success = await ref
        .read(donationProvider.notifier)
        .donate(amountCents: amountCents);

    if (!mounted) return;

    if (success) {
      final donation = ref.read(donationProvider).lastDonation;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: NafiaColors.positive, size: 28),
              SizedBox(width: 10),
              Text('Thank You!'),
            ],
          ),
          content: Text(
            'Your donation of ${donation?.formattedAmount ?? '\$${dollars.toStringAsFixed(2)}'} '
            'has been submitted.\n\nStatus: ${donation?.status ?? 'processing'}',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _amountController.clear();
              },
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } else {
      final error = ref.read(donationProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Donation failed'),
          backgroundColor: NafiaColors.negative,
        ),
      );
    }
  }

  Future<void> _createRecurring(
    String interval,
    int? weeklyDay,
    String? monthlyTiming,
    String masjidName,
    String fundName,
  ) async {
    final text = _amountController.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final dollars = double.tryParse(text);
    if (dollars == null || dollars <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Enter a valid amount')));
      return;
    }
    final amountCents = (dollars * 100).round();
    final success = await ref
        .read(donationProvider.notifier)
        .createRecurring(
          amountCents: amountCents,
          interval: interval,
          weeklyDay: weeklyDay,
          monthlyTiming: monthlyTiming,
          masjidName: masjidName,
          fundName: fundName,
        );
    if (!mounted) return;
    if (success) {
      final intervalLabel = interval == 'weekly'
          ? 'every ${_weeklyDayName(weeklyDay ?? 1)}'
          : monthlyTiming == 'beginning'
          ? 'on the 1st of every month'
          : 'on the last day of every month';
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.autorenew_rounded, color: NafiaColors.brand, size: 28),
              SizedBox(width: 10),
              Text('Donation Set Up!'),
            ],
          ),
          content: Text(
            '\$${dollars.toStringAsFixed(2)} will be sent to $masjidName '
            '($fundName) $intervalLabel.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _amountController.clear();
                context.pop(); // return to giving screen
              },
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } else {
      final error = ref.read(donationProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Failed to set up recurring donation'),
          backgroundColor: NafiaColors.negative,
        ),
      );
    }
  }

  static String _weeklyDayName(int day) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[(day - 1).clamp(0, 6)];
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(donationProvider);

    return Scaffold(
      backgroundColor: NafiaColors.scaffold,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: NafiaColors.textPrimary,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'Sadaqah',
          style: TextStyle(
            color: NafiaColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
      ),
      body: state.isLoading && !state.hasPaymentMethod
          ? const Center(child: CircularProgressIndicator())
          : state.hasPaymentMethod
          ? _DonateView(
              amountController: _amountController,
              isLoading: state.isLoading,
              paymentMethods: state.paymentMethods,
              selectedPaymentMethodId: state.selectedPaymentMethodId,
              onSelectPaymentMethod: (id) =>
                  ref.read(donationProvider.notifier).selectPaymentMethod(id),
              onDonate: _donate,
              onCreateRecurring: _createRecurring,
              onAddPaymentMethod: _setupPaymentMethod,
            )
          : _SetupView(isLoading: _settingUp, onSetup: _setupPaymentMethod),
    );
  }
}

// ── Setup view (first time) ───────────────────────────────────────────────────
class _SetupView extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onSetup;

  const _SetupView({required this.isLoading, required this.onSetup});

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
          const Text(
            'Set Up Payment',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Add a payment method once and donate anytime — securely processed by Stripe.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: NafiaColors.textSecondary,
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
class _DonateView extends StatefulWidget {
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
  )
  onCreateRecurring;
  final VoidCallback onAddPaymentMethod;

  const _DonateView({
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
  State<_DonateView> createState() => _DonateViewState();
}

class _DonateViewState extends State<_DonateView> {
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
              const Text(
                'Find your Masjid',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: NafiaColors.textPrimary,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Donate to a verified mosque near you',
                style: TextStyle(
                  fontSize: 14,
                  color: NafiaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: NafiaColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: NafiaShadows.card,
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: const TextStyle(
                    fontSize: 14,
                    color: NafiaColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search by name or city...',
                    hintStyle: const TextStyle(
                      fontSize: 14,
                      color: NafiaColors.textMuted,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: NafiaColors.textMuted,
                      size: 20,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            child: const Icon(
                              Icons.close_rounded,
                              color: NafiaColors.textMuted,
                              size: 18,
                            ),
                          )
                        : null,
                    border: InputBorder.none,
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
              ? const Center(
                  child: Text(
                    'No mosques found',
                    style: TextStyle(
                      color: NafiaColors.textMuted,
                      fontSize: 14,
                    ),
                  ),
                )
              : Container(
                  margin: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  decoration: BoxDecoration(
                    color: NafiaColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: NafiaShadows.card,
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: masjids.length,
                    separatorBuilder: (_, __) => const Divider(
                      height: 1,
                      indent: 62,
                      color: NafiaColors.border,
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
                              ? NafiaColors.brandLight
                              : NafiaColors.surface,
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
                                      : NafiaColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  Icons.mosque_rounded,
                                  size: 17,
                                  color: selected
                                      ? Colors.white
                                      : NafiaColors.textMuted,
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
                                            : NafiaColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      masjids[i].city,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: NafiaColors.textMuted,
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
                                      ? NafiaColors.brandLight
                                      : NafiaColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${masjids[i].distanceKm.toStringAsFixed(1)} km',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: selected
                                        ? NafiaColors.brand
                                        : NafiaColors.textMuted,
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
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.fromBorderSide(
                                        BorderSide(
                                          color: NafiaColors.border,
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
            _ContextPill(
              icon: Icons.mosque_rounded,
              label: masjid.name,
              onTap: () => _goToStep(0),
            ),
          const SizedBox(height: 14),
          const Text(
            'Where should it go?',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Choose the fund that matters most to you',
            style: TextStyle(fontSize: 14, color: NafiaColors.textSecondary),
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
                        ? NafiaColors.brandLight
                        : NafiaColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: NafiaShadows.card,
                    border: Border.all(
                      color: selected ? NafiaColors.brand : NafiaColors.border,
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
                              : NafiaColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          f.icon,
                          size: 20,
                          color: selected
                              ? Colors.white
                              : NafiaColors.textMuted,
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
                                    : NafiaColors.textPrimary,
                              ),
                            ),
                            Text(
                              f.description,
                              style: TextStyle(
                                fontSize: 12,
                                color: selected
                                    ? NafiaColors.brand.withValues(alpha: 0.7)
                                    : NafiaColors.textMuted,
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
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.fromBorderSide(
                                BorderSide(
                                  color: NafiaColors.border,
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
                  _ContextPill(
                    icon: Icons.mosque_rounded,
                    label: masjid.name,
                    onTap: () => _goToStep(0),
                  ),
                if (fund != null)
                  _ContextPill(
                    icon: fund.icon,
                    label: fund.label,
                    onTap: () => _goToStep(1),
                  ),
              ],
            ),
          const SizedBox(height: 14),
          const Text(
            'Your donation',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Every amount makes a difference',
            style: TextStyle(fontSize: 14, color: NafiaColors.textSecondary),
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
                            ? NafiaColors.brandLight
                            : NafiaColors.surface,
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
                                : NafiaColors.textSecondary,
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
              color: NafiaColors.surface,
              borderRadius: BorderRadius.circular(14),
              boxShadow: NafiaShadows.card,
              border: Border.all(color: NafiaColors.border),
            ),
            child: Row(
              children: [
                const Text(
                  '\$',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: NafiaColors.textMuted,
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
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: NafiaColors.textPrimary,
                      letterSpacing: -0.5,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: '0.00',
                      hintStyle: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: NafiaColors.textMuted,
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
          const Text(
            'Frequency',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: NafiaColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          // One-time / Recurring toggle
          Container(
            decoration: BoxDecoration(
              color: NafiaColors.surface,
              borderRadius: BorderRadius.circular(14),
              boxShadow: NafiaShadows.card,
            ),
            child: Row(
              children: [
                _FrequencyToggleOption(
                  label: 'One-time',
                  icon: Icons.bolt_rounded,
                  selected: !_isRecurring,
                  onTap: () => setState(() => _isRecurring = false),
                  isLeft: true,
                ),
                _FrequencyToggleOption(
                  label: 'Recurring',
                  icon: Icons.autorenew_rounded,
                  selected: _isRecurring,
                  onTap: () => setState(() => _isRecurring = true),
                  isLeft: false,
                ),
              ],
            ),
          ),
          // Recurring sub-options
          if (_isRecurring) ..._buildRecurringOptions(),
          const SizedBox(height: 24),
          // Payment method header
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Payment Method',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textSecondary,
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
                    color: NafiaColors.brandLight,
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
                color: NafiaColors.surface,
                borderRadius: BorderRadius.circular(14),
                boxShadow: NafiaShadows.card,
              ),
              child: const Text(
                'No payment methods on file.',
                style: TextStyle(fontSize: 13, color: NafiaColors.textMuted),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: NafiaColors.surface,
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
                          ? NafiaColors.brandLight
                          : NafiaColors.surface,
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
                                  : NafiaColors.surfaceElevated,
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
                                        : NafiaColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Exp ${pm.expMonth.toString().padLeft(2, '0')}/${pm.expYear}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: NafiaColors.textMuted,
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
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.fromBorderSide(
                                    BorderSide(
                                      color: NafiaColors.border,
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
          color: NafiaColors.surface,
          borderRadius: BorderRadius.circular(14),
          boxShadow: NafiaShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Weekly / Monthly
            Row(
              children: [
                _PillChip(
                  label: 'Weekly',
                  selected: _recurringInterval == 'weekly',
                  onTap: () => setState(() => _recurringInterval = 'weekly'),
                ),
                const SizedBox(width: 8),
                _PillChip(
                  label: 'Monthly',
                  selected: _recurringInterval == 'monthly',
                  onTap: () => setState(() => _recurringInterval = 'monthly'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_recurringInterval == 'weekly') ...[
              const Text(
                'Which day?',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textMuted,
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
                                ? NafiaColors.brandLight
                                : NafiaColors.surfaceElevated,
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
                                    : NafiaColors.textMuted,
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
              const Text(
                'When in the month?',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _PillChip(
                    label: 'Beginning of month',
                    icon: Icons.first_page_rounded,
                    selected: _monthlyTiming == 'beginning',
                    onTap: () => setState(() => _monthlyTiming = 'beginning'),
                  ),
                  const SizedBox(width: 8),
                  _PillChip(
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
                color: NafiaColors.surfaceElevated,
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
                      style: const TextStyle(
                        fontSize: 12,
                        color: NafiaColors.textSecondary,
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
        decoration: const BoxDecoration(
          color: NafiaColors.scaffold,
          border: Border(
            top: BorderSide(color: NafiaColors.border, width: 0.5),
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
                        : NafiaColors.border,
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
                          color: canProceed ? null : NafiaColors.border,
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
                                            : NafiaColors.textMuted,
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
              const Text(
                'Select an option to continue',
                style: TextStyle(
                  fontSize: 12,
                  color: NafiaColors.textMuted,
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

// ── Frequency toggle option ────────────────────────────────────────────────────
class _FrequencyToggleOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool isLeft;

  const _FrequencyToggleOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    required this.isLeft,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          margin: EdgeInsets.only(
            left: isLeft ? 3 : 0,
            right: isLeft ? 0 : 3,
            top: 3,
            bottom: 3,
          ),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? NafiaColors.brandLight : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            border: selected
                ? Border.all(color: NafiaColors.brand, width: 1.5)
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? NafiaColors.brand : NafiaColors.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? NafiaColors.brand
                      : NafiaColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Pill chip ──────────────────────────────────────────────────────────────────
class _PillChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _PillChip({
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
              ? NafiaColors.brandLight
              : NafiaColors.surfaceElevated,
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
                color: selected ? NafiaColors.brand : NafiaColors.textMuted,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? NafiaColors.brand : NafiaColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Context pill ───────────────────────────────────────────────────────────────
class _ContextPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ContextPill({required this.icon, required this.label, this.onTap});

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
        color: NafiaColors.brandLight,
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
