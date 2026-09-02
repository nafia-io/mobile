import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/goal.dart';
import '../../utils/currency_format.dart';
import '../date_picker_field.dart';

/// Sheet for recording money paid toward a goal that we never saw — cash, or a
/// transfer from an account that isn't linked.
///
/// This is deliberately the *spent* side of a goal, never the saved side. Saved
/// progress is computed from the user's real monthly net flow, so letting them type
/// a number into it would be inventing savings. What this captures is the opposite
/// and genuinely untrackable: "I saved $1,000 and paid $250 of it in cash."
///
/// Returns true when a spend was recorded, so the caller can refresh.
Future<bool?> showGoalSpendSheet(BuildContext context, Goal goal, {required String currency}) {
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => GoalSpendSheet(goal: goal, currency: currency),
  );
}

class GoalSpendSheet extends StatefulWidget {
  final Goal goal;

  /// Injected so widget tests can drive validation and submission without HTTP.
  /// Defaults to the real API call at the call site in `goal_detail_screen.dart`.
  final Future<void> Function(String name, double amount, DateTime date)? onSubmit;

  /// The user's reporting currency — a manual spend is entered and shown in it.
  final String currency;

  const GoalSpendSheet({
    super.key,
    required this.goal,
    required this.currency,
    this.onSubmit,
  });

  @override
  State<GoalSpendSheet> createState() => _GoalSpendSheetState();
}

class _GoalSpendSheetState extends State<GoalSpendSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _nameController;
  late DateTime _date;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController()..addListener(_onChanged);
    // Pre-filled with the goal's own name: most of these are "money toward the car",
    // so the common case is one tap on the amount and done.
    _nameController = TextEditingController(text: widget.goal.name)
      ..addListener(_onChanged);
    _date = DateTime.now();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() => _error = null);

  double? get _amount {
    final parsed = double.tryParse(_amountController.text.trim());
    return (parsed == null || parsed <= 0) ? null : parsed;
  }

  /// Mirrors the server's rules, so an invalid entry is caught before a round-trip
  /// rather than coming back as a bare 400.
  bool get _isValid => _amount != null && _nameController.text.trim().isNotEmpty;

  Future<void> _submit() async {
    final amount = _amount;
    if (amount == null || !_isValid || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onSubmit?.call(_nameController.text.trim(), amount, _date);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = "Couldn't save that payment. Try again, inshaAllah.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final fmt = currencyFormatFor(widget.currency, decimalDigits: 0);
    final today = DateTime.now();

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Add a Payment',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: context.nc.textPrimary,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Money you put toward ${widget.goal.name} outside your linked '
              'accounts. This tracks what you’ve spent — it won’t change '
              'your saved total.',
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: context.nc.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),

            _FieldLabel('Amount'),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: context.nc.textPrimary,
              ),
              decoration: _fieldDecoration(
                context,
                hint: '0',
                prefixText: '\$ ',
              ),
            ),
            const SizedBox(height: 16),

            _FieldLabel('What was it for?'),
            const SizedBox(height: 8),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 255,
              style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
              decoration: _fieldDecoration(
                context,
                hint: 'e.g. Cash deposit',
                counter: const SizedBox.shrink(),
              ),
            ),
            const SizedBox(height: 16),

            _FieldLabel('Date'),
            const SizedBox(height: 8),
            DatePickerField(
              date: _date,
              clearable: false,
              // A payment can't be in the future, and the server rejects anything
              // over ten years old to keep the goal history walk bounded.
              firstDate: DateTime(today.year - 10, today.month, today.day),
              lastDate: today,
              onChanged: (picked) {
                if (picked != null) setState(() => _date = picked);
              },
            ),
            const SizedBox(height: 8),
            Text(
              'Recorded against ${DateFormat.yMMMM().format(_date)}.',
              style: TextStyle(fontSize: 11, color: context.nc.textMuted),
            ),

            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.negative,
                ),
              ),
            ],

            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: (!_isValid || _submitting) ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: NafiaColors.brand,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      NafiaColors.brand.withValues(alpha: 0.5),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : Text(
                        _amount == null
                            ? 'Add Payment'
                            : 'Add ${fmt.format(_amount)}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(
    BuildContext context, {
    required String hint,
    String? prefixText,
    Widget? counter,
  }) =>
      InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: context.nc.textMuted),
        prefixText: prefixText,
        counter: counter,
        filled: true,
        fillColor: context.nc.muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NafiaColors.brand, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      );
}

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: context.nc.textSecondary,
        ),
      );
}
