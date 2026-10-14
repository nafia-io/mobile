import 'dart:async';
import '../providers/data_refresh.dart';
import '../providers/data_changes.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/charity_organization.dart';
import '../models/donation_quote.dart';
import '../providers/charity_organizations_provider.dart';
import '../providers/donation_provider.dart';
import '../providers/donor_profile_provider.dart';
import '../services/api_service.dart';
import '../utils/currency_format.dart';
import '../widgets/amount_input.dart';
import '../widgets/donations/donate/amount_step.dart';
import '../widgets/donations/donate/fund_step.dart';
import '../widgets/donations/donate/masjid_step.dart';
import '../widgets/donations/donate/review_step.dart';
import '../widgets/goals/create/create_widgets.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/navigation/header_back_button.dart' show popOrGoHome;
import '../widgets/nafia_switch.dart';
import '../widgets/top_toast.dart';
import '../widgets/wizard_bottom_bar.dart';
import 'donation_success_screen.dart';

/// Giving to a masjid, one question to a screen, in the grammar of Create goal: which masjid,
/// which fund, how much (and how often), then review and give.
///
/// Masjid and fund are answered by a tap: the choice shows for a beat and the next question slides
/// in (the goal flow's 320ms ease-out). Amount and review keep the pinned button, and the last one
/// names the total it charges. Location is offered on the masjid question, never assumed.
class MasjidSelectionScreen extends ConsumerStatefulWidget {
  const MasjidSelectionScreen({super.key});

  @override
  ConsumerState<MasjidSelectionScreen> createState() => _MasjidSelectionScreenState();
}

const _kPickPause = Duration(milliseconds: 180);
const _kSlide = Duration(milliseconds: 320);
const _kSteps = 4;

class _MasjidSelectionScreenState extends ConsumerState<MasjidSelectionScreen> {
  final _pages = PageController();
  final _amount = TextEditingController();
  final _amountFocus = FocusNode();
  int _index = 0;

  /// Bumped on every move, so a pause started by a tap the user has since overtaken does not move
  /// the flow a second time.
  int _nav = 0;

  CharityOrganization? _org;
  CharityFund? _fund;

  DonateFrequency _frequency = DonateFrequency.once;
  int _weeklyDay = DateTime.friday;
  String _monthlyTiming = 'beginning';

  bool _submitting = false;
  bool _coverFee = false;

  /// The server's breakdown for the current fund and amount; null while loading or after a failure.
  DonationQuote? _quote;
  bool _quoteLoading = false;
  bool _quoteFailed = false;
  int _quoteRequestId = 0;

  @override
  void initState() {
    super.initState();
    _amount.addListener(_onAmountChanged);
    // A tax receipt carries the donor's legal name and address, so giving starts by having them.
    // Asked before anything else on this screen, never half way through a gift.
    Future.microtask(() async {
      if (!mounted) return;
      final ok = await ensureDonorDetails(context, ref);
      if (!mounted) return;
      if (!ok) {
        popOrGoHome(context);
      }
    });
    // Checks location without prompting, then loads: nearest first if already allowed, A–Z if not.
    Future.microtask(() {
      if (!mounted) return;
      ref
          .read(charityOrganizationsProvider.notifier)
          .initialize(firstPageSize: charityFirstPageSize(MediaQuery.sizeOf(context).height));
    });
  }

  @override
  void dispose() {
    _amount.removeListener(_onAmountChanged);
    _amount.dispose();
    _amountFocus.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _onAmountChanged() {
    if (mounted) setState(() {});
  }

  bool get _recurring => _frequency != DonateFrequency.once;

  /// The fund's own currency: what the amount is entered in and what the masjid receives.
  String get _currency => _fund?.currency ?? kDefaultCurrency;

  int get _donationCents => toMinorUnits(AmountInput.parse(_amount.text) ?? 0, _currency);

  int get _feeCents => _coverFee ? (_quote?.coveredFeeAmount ?? 0) : 0;

  int get _totalCents => _donationCents + _feeCents;

  String get _schedule => donateScheduleLabel(_frequency, _weeklyDay, _monthlyTiming);

  // ── Navigation ────────────────────────────────────────────────────────────

  void _goTo(int i) {
    if (i < 0 || i >= _kSteps) return;
    FocusScope.of(context).unfocus();
    _nav++;
    setState(() => _index = i);
    if (_pages.hasClients) _pages.animateToPage(i, duration: _kSlide, curve: Curves.easeOutCubic);
    if (i == 2) {
      // The amount is the question; the keyboard comes up once the page has arrived.
      final mark = _nav;
      Timer(_kSlide, () {
        if (mounted && mark == _nav && _index == 2) _amountFocus.requestFocus();
      });
    }
    if (i == 3) {
      // Loaded on demand and cached for the session by the provider.
      ref.read(donationProvider.notifier).checkPaymentStatus();
      _fetchQuote();
    }
  }

  void _back() {
    if (_submitting) return;
    if (_index > 0) {
      _goTo(_index - 1);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  /// A choice was tapped: let it show, then go on.
  void _picked(int next) {
    HapticFeedback.selectionClick();
    final mark = ++_nav;
    Timer(_kPickPause, () {
      if (!mounted || mark != _nav) return;
      _goTo(next);
    });
  }

  void _pickMasjid(CharityOrganization org) {
    if (_org?.id != org.id) _fund = null;
    setState(() => _org = org);
    // Start the banner and description now, so they are there when the page arrives.
    ref.read(charityOrganizationProfileProvider(org.id));
    _picked(1);
  }

  void _pickFund(CharityFund fund) {
    setState(() {
      if (_fund?.id != fund.id) _quote = null;
      _fund = fund;
    });
    _picked(2);
  }

  void _fundUnavailable() {
    HapticFeedback.lightImpact();
    showTopToast(context, message: 'This fund isn’t taking donations yet. Try another, or check back soon.');
  }

  // ── Quote ─────────────────────────────────────────────────────────────────

  void _toggleCoverFee() {
    setState(() => _coverFee = !_coverFee);
    _fetchQuote();
  }

  /// Every figure on the review comes from here: the server converts at its rate and splits the
  /// fees exactly as the charge will.
  Future<void> _fetchQuote() async {
    final fund = _fund;
    final amount = _donationCents;
    if (fund == null || amount <= 0) return;
    final requestId = ++_quoteRequestId;
    setState(() {
      _quoteLoading = true;
      _quoteFailed = false;
    });
    try {
      final quote = await SadaqahApi.quoteDonation(
        fundId: fund.id,
        amountMinorUnits: amount,
        currency: fund.currency,
        coverFees: _coverFee,
      );
      if (!mounted || requestId != _quoteRequestId) return;
      setState(() {
        _quote = quote;
        _quoteLoading = false;
      });
    } catch (e) {
      debugPrint('quoteDonation failed (fund ${fund.id}, $amount): $e');
      if (!mounted || requestId != _quoteRequestId) return;
      setState(() {
        _quote = null;
        _quoteLoading = false;
        _quoteFailed = true;
      });
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final donation = ref.watch(donationProvider);
    final bar = _bar(donation);
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: context.nc.scaffold,
        appBar: NafiaAppBar(title: 'Donate', onBack: _back),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
              child: GoalProgressBar(index: _index, total: _kSteps, pages: _pages),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _kSteps,
                itemBuilder: (context, i) => i == 0
                    // The list lays itself out (search, location, a long list of masjids).
                    ? DonateMasjidStep(
                        key: const ValueKey('donate-step-0'),
                        selectedId: _org?.id,
                        onPicked: _pickMasjid,
                      )
                    : SingleChildScrollView(
                        key: ValueKey('donate-step-$i'),
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                        child: _step(i, donation),
                      ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: bar ?? SizedBox(width: double.infinity, height: MediaQuery.paddingOf(context).bottom * 0.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _step(int i, DonationState donation) {
    final org = _org;
    final fund = _fund;
    if (org == null) return const SizedBox.shrink();
    if (i == 1) {
      return DonateFundStep(
        org: org,
        selectedFundId: fund?.id,
        onPicked: _pickFund,
        onUnavailable: (_) => _fundUnavailable(),
      );
    }
    if (fund == null) return const SizedBox.shrink();
    if (i == 2) {
      return DonateAmountStep(
        org: org,
        fund: fund,
        controller: _amount,
        focusNode: _amountFocus,
        frequency: _frequency,
        weeklyDay: _weeklyDay,
        monthlyTiming: _monthlyTiming,
        onFrequency: (f) {
          HapticFeedback.selectionClick();
          setState(() => _frequency = f);
        },
        onWeeklyDay: (d) {
          HapticFeedback.selectionClick();
          setState(() => _weeklyDay = d);
        },
        onMonthlyTiming: (t) => setState(() => _monthlyTiming = t),
        onSubmit: () {
          if (_donationCents > 0) _goTo(3);
        },
      );
    }
    return DonateReviewStep(
      org: org,
      fund: fund,
      scheduleLabel: _schedule,
      donationCents: _donationCents,
      feeCents: _feeCents,
      currency: _currency,
      recurring: _recurring,
      paymentMethods: donation.paymentMethods,
      paymentMethodsLoading: donation.isLoading && !donation.paymentStatusChecked,
      selectedPaymentMethodId: donation.selectedPaymentMethodId,
      onSelectPaymentMethod: (id) => ref.read(donationProvider.notifier).selectPaymentMethod(id),
      onAddCard: _submitting ? null : _showAddCardSheet,
      coverFee: _coverFee,
      onToggleCoverFee: _toggleCoverFee,
      quote: _quote,
      quoteLoading: _quoteLoading,
      quoteFailed: _quoteFailed,
      onRetryQuote: _fetchQuote,
      onChangeFund: () => _goTo(1),
      onChangeAmount: () => _goTo(2),
    );
  }

  /// The pinned button for the amount and the review; null for the two questions answered by a tap.
  Widget? _bar(DonationState donation) {
    switch (_index) {
      case 2:
        return WizardBottomBar(
          buttonKey: const Key('donate-next'),
          label: 'Continue',
          helper: 'Next: review and pay',
          enabled: _donationCents > 0,
          loading: false,
          onPressed: () => _goTo(3),
        );
      case 3:
        final total = formatMinorUnits(_totalCents, _currency);
        final noCard = donation.paymentStatusChecked && donation.paymentMethods.isEmpty;
        final waitingOnFee = _coverFee && _quoteLoading;
        return WizardBottomBar(
          buttonKey: const Key('donate-give'),
          label: noCard ? 'Add a card to give $total' : 'Give $total',
          helper: _recurring ? '$_schedule · stop anytime from Sadaqah' : 'Charged once · secured by Stripe',
          enabled: !_submitting && !waitingOnFee && (noCard || donation.selectedPaymentMethodId != null),
          loading: _submitting,
          checking: waitingOnFee,
          onPressed: noCard ? _showAddCardSheet : _submitWithSelectedMethod,
        );
      default:
        return null;
    }
  }

  // ── Paying ────────────────────────────────────────────────────────────────

  Future<void> _submitWithSelectedMethod() async {
    setState(() => _submitting = true);
    final notifier = ref.read(donationProvider.notifier);
    final ok = _recurring
        ? await notifier.createRecurring(
            amountCents: _totalCents,
            interval: _frequency == DonateFrequency.weekly ? 'weekly' : 'monthly',
            weeklyDay: _frequency == DonateFrequency.weekly ? _weeklyDay : null,
            monthlyTiming: _frequency == DonateFrequency.monthly ? _monthlyTiming : null,
            masjidName: _org?.name ?? '',
            fundName: _fund?.label ?? '',
            currency: _currency,
            charityOrganizationId: _org?.id,
            fundId: _fund?.id,
          )
        : await notifier.donate(
            amountCents: _totalCents,
            currency: _currency,
            charityOrganizationId: _org?.id,
            fundId: _fund?.id,
            fundLabel: _fund?.label,
          );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      _showSuccessAndClose();
    } else {
      _showError(ref.read(donationProvider).error ?? 'Something went wrong');
    }
  }

  /// Add a card, choosing whether to keep it. A recurring gift must keep it: there is nowhere
  /// else for the next charge to come from.
  Future<void> _showAddCardSheet() async {
    var save = true;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: context.nc.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final nc = sheetCtx.nc;
          final effectiveSave = _recurring || save;
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: nc.border, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Add a card', style: NafiaNumberText.style(fontSize: 24, color: nc.textPrimary)),
                  const SizedBox(height: 4),
                  Text(
                    'Enter it securely with Stripe on the next screen.',
                    style: TextStyle(fontSize: 13, color: nc.textSecondary),
                  ),
                  const SizedBox(height: 20),
                  Semantics(
                    toggled: effectiveSave,
                    label: 'Save for future donations',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _recurring ? null : () => setSheetState(() => save = !save),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        decoration: BoxDecoration(color: nc.muted, borderRadius: BorderRadius.circular(16)),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Save for future donations',
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: nc.textPrimary),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _recurring
                                        ? 'Needed for a gift that repeats.'
                                        : 'Turn off to use this card just once.',
                                    style: TextStyle(fontSize: 12, color: nc.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            IgnorePointer(
                              child: Opacity(
                                opacity: _recurring ? 0.5 : 1,
                                child: NafiaSwitch(value: effectiveSave, onChanged: (_) {}),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      key: const Key('donate-add-card-continue'),
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        if (effectiveSave) {
                          _addNewCard();
                        } else {
                          _payOnceWithoutSaving();
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: NafiaColors.brand,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: Text(
                        effectiveSave ? 'Continue' : 'Pay ${formatMinorUnits(_totalCents, _currency)} once',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _addNewCard() async {
    setState(() => _submitting = true);
    try {
      final session = await SadaqahApi.setupStripePayment();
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
      if (!ok) _showError(ref.read(donationProvider).error ?? 'Could not save card');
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

  /// Charges a freshly entered card once, without saving it.
  Future<void> _payOnceWithoutSaving() async {
    setState(() => _submitting = true);
    try {
      final session = await ref
          .read(donationProvider.notifier)
          .createPaymentIntent(
            amountCents: _totalCents,
            currency: _currency,
            charityOrganizationId: _org?.id,
            fundId: _fund?.id,
            fundLabel: _fund?.label,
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
      final ok = await ref
          .read(donationProvider.notifier)
          .confirmPaymentIntent(session.paymentIntentId, cardWasSaved: false);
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
    // The Sadaqah tab is mounted underneath this flow, and the monthly summaries add succeeded
    // donations to the sadaqah figure, so Home and Insights move too.
    ref.read(dataRefreshProvider.notifier).notify(DataChange.donated);
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, animation, _) => FadeTransition(
          opacity: animation,
          child: DonationSuccessScreen(
            masjidName: _org?.name ?? 'the masjid',
            fundLabel: _fund?.label ?? 'General Fund',
            // What was charged, not _donationCents, which understates it when the fee was covered.
            amountCents: _totalCents,
            coveredFeeCents: _feeCents,
            currency: _currency,
            isRecurring: _recurring,
            recurringSummary: _recurring ? _schedule : null,
            charityId: _org?.id,
            logoUrl: _org?.logoUrl,
            taxReceipt: _org?.taxReceipts,
            onDone: () {
              final nav = Navigator.of(context, rootNavigator: true);
              nav.pop(); // success screen
              nav.pop(); // the donation flow, back to where it was opened
            },
            onViewReceipts: () {
              final router = GoRouter.of(context);
              final nav = Navigator.of(context, rootNavigator: true);
              nav.pop(); // success screen
              nav.pop(); // the donation flow
              router.push('/tax-receipts');
            },
          ),
        ),
      ),
    );
  }

  void _showError(String message) => showTopToast(context, message: message);
}
