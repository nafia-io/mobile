import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import '../config/theme.dart';
import '../models/donation.dart';
import '../services/api_service.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/skeleton_text.dart';
import '../widgets/top_toast.dart';

/// Manage saved cards. **Fully functional while the subscription is expired** — this
/// screen and its four endpoints are on the backend's ungated allowlist, because a
/// locked-out user must still be able to fix how they pay in order to resubscribe. It is
/// therefore never wrapped in any read-only guard.
class PaymentMethodsScreen extends ConsumerStatefulWidget {
  const PaymentMethodsScreen({super.key});

  @override
  ConsumerState<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends ConsumerState<PaymentMethodsScreen> {
  List<SavedPaymentMethod>? _methods;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final m = await ApiService.fetchPaymentMethods();
      if (mounted) setState(() => _methods = m);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _addCard() async {
    setState(() => _busy = true);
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
      await ApiService.confirmStripeSetup(session.setupIntentId);
      await _load();
    } on StripeException catch (e) {
      if (e.error.code != FailureCode.Canceled && mounted) {
        showTopToast(context, message: e.error.localizedMessage ?? 'Card setup failed');
      }
    } catch (e) {
      if (mounted) showTopToast(context, message: 'Could not add card: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(SavedPaymentMethod pm) async {
    final ok = await showConfirmationSheet(
      context,
      title: 'Remove card?',
      body: 'This card ending ${pm.last4} will be removed. You can add it again later.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ApiService.deletePaymentMethod(pm.paymentMethodId);
      await _load();
    } catch (e) {
      if (mounted) showTopToast(context, message: 'Could not remove card: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final methods = _methods;

    Widget body;
    if (_error != null && methods == null) {
      body = Center(child: FetchErrorState(onRetry: _load));
    } else if (methods == null) {
      body = ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
        itemCount: 3,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => Container(
          height: 64,
          decoration: BoxDecoration(
            color: nc.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: nc.border),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(Icons.credit_card_rounded, color: nc.textMuted, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: SkeletonText(
                    style: TextStyle(fontSize: 14, color: nc.textPrimary),
                    sample: 'Mastercard •••• 4242',
                    widthFactor: 0.55,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else if (methods.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.credit_card_off_rounded, size: 40, color: nc.textMuted),
              const SizedBox(height: 12),
              Text('No saved cards yet',
                  style: TextStyle(color: nc.textSecondary, fontSize: 14)),
            ],
          ),
        ),
      );
    } else {
      body = ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
        itemCount: methods.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final pm = methods[i];
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: nc.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: nc.border),
            ),
            child: Row(
              children: [
                Icon(Icons.credit_card_rounded, color: nc.textSecondary, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_brandLabel(pm.brand)} •••• ${pm.last4}',
                        style: TextStyle(
                          color: nc.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Expires ${pm.expMonth.toString().padLeft(2, '0')}/${pm.expYear % 100}',
                        style: TextStyle(color: nc.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _busy ? null : () => _remove(pm),
                  icon: Icon(Icons.delete_outline_rounded, color: nc.textMuted),
                ),
              ],
            ),
          );
        },
      );
    }

    return Scaffold(
      backgroundColor: nc.scaffold,
      appBar: const NafiaAppBar(title: 'Payment methods'),
      floatingActionButton: FloatingAddButton(onTap: _busy ? () {} : _addCard),
      body: body,
    );
  }

  String _brandLabel(String brand) {
    switch (brand.toLowerCase()) {
      case 'visa':
        return 'Visa';
      case 'mastercard':
        return 'Mastercard';
      case 'amex':
        return 'Amex';
      case 'discover':
        return 'Discover';
      default:
        return brand.isEmpty ? 'Card' : brand[0].toUpperCase() + brand.substring(1);
    }
  }
}
