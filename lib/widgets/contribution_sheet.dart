import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../utils/currency_format.dart';
import 'amount_input.dart';
import 'date_picker_field.dart';

/// "Add a contribution": a payment made toward a debt, typed in — how much, and the day it was made
/// (today by default, never later). The one sheet for it everywhere: the debt in Amana and the
/// pay-down goal made for it record the same thing on the same ledger.
///
/// [onSave] does the recording; the sheet closes when it returns, and stays open (saying so) when it
/// throws. [remaining] is what is still owed, in [currency], and caps the amount.
Future<void> showContributionSheet(
  BuildContext context, {
  required String title,
  required String paidLine,
  required String currency,
  required double remaining,
  required Color accent,
  required Future<void> Function(double amount, DateTime paidOn) onSave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ContributionSheet(title: title, paidLine: paidLine, currency: currency, remaining: remaining, accent: accent, onSave: onSave),
  );
}

class ContributionSheet extends StatefulWidget {
  final String title;

  /// "$400 paid of $1,200": where the debt stands.
  final String paidLine;
  final String currency;
  final double remaining;
  final Color accent;
  final Future<void> Function(double amount, DateTime paidOn) onSave;

  const ContributionSheet({
    super.key,
    required this.title,
    required this.paidLine,
    required this.currency,
    required this.remaining,
    required this.accent,
    required this.onSave,
  });

  @override
  State<ContributionSheet> createState() => _ContributionSheetState();
}

class _ContributionSheetState extends State<ContributionSheet> {
  double? _amount;
  late DateTime _paidOn = _today();
  bool _saving = false;
  String? _error;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _valid => _amount != null && _amount! > 0 && _amount! <= widget.remaining + 0.005;

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_amount!, _paidOn);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Couldn’t save that. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final remain = formatAmount(widget.remaining, widget.currency);
    final over = _amount != null && _amount! > widget.remaining + 0.005;
    return Container(
      decoration: BoxDecoration(color: nc.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: nc.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 20),
            Text(widget.title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: nc.textPrimary, letterSpacing: -0.3)),
            const SizedBox(height: 4),
            Text(widget.paidLine, style: TextStyle(fontSize: 14, color: nc.textSecondary)),
            const SizedBox(height: 22),
            // A contribution pays down *this* debt, and the server never restamps its currency, so the
            // figure typed here is in the debt's currency, not whatever the user reports in.
            Text('AMOUNT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: nc.textMuted, letterSpacing: 0.8)),
            const SizedBox(height: 6),
            AmountInput(
              fieldKey: const Key('contribution-amount'),
              currencyCode: widget.currency,
              hint: 'Up to $remain',
              autofocus: true,
              accent: widget.accent,
              errorText: over ? 'More than the $remain still owed' : null,
              onChanged: (v) => setState(() => _amount = v),
            ),
            const SizedBox(height: 16),
            Text('PAID ON', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: nc.textMuted, letterSpacing: 0.8)),
            const SizedBox(height: 6),
            DatePickerField(
              key: const Key('contribution-date'),
              date: _paidOn,
              clearable: false,
              lastDate: _today(),
              onChanged: (d) => setState(() => _paidOn = d ?? _paidOn),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(fontSize: 12.5, color: nc.negative)),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                key: const Key('contribution-save'),
                onPressed: (_saving || !_valid) ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.accent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: widget.accent.withValues(alpha: 0.35),
                  disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: _saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Save contribution', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
