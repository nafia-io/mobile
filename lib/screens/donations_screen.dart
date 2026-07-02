import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/donation_provider.dart';
import '../services/api_service.dart';
import '../widgets/donations/donations_widgets.dart';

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
                context.pop();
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
          ? DonateView(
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
          : SetupView(isLoading: _settingUp, onSetup: _setupPaymentMethod),
    );
  }
}
