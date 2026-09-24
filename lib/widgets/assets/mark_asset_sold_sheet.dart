import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/user_asset.dart';
import '../../providers/asset_types_provider.dart';
import '../../utils/category_color.dart';
import '../../utils/currency_format.dart';
import '../currency_picker_sheet.dart';
import '../date_picker_field.dart';

/// The values a "mark as sold" confirmation collected — see
/// [showMarkAssetSoldSheet].
class MarkAssetSoldResult {
  final DateTime disposedOn;
  final double soldValue;
  final String soldCurrency;
  const MarkAssetSoldResult({
    required this.disposedOn,
    required this.soldValue,
    required this.soldCurrency,
  });
}

/// Collects the sale date, value and currency for marking [asset] sold — the
/// value/currency fields are required (can't submit without a value > 0) but
/// default to the asset's own recorded value/currency, since "I sold it for
/// what it was worth" is the common case. Returns null if dismissed.
Future<MarkAssetSoldResult?> showMarkAssetSoldSheet(
  BuildContext context, {
  required UserAsset asset,
}) {
  return showModalBottomSheet<MarkAssetSoldResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MarkAssetSoldSheet(asset: asset),
  );
}

class _MarkAssetSoldSheet extends ConsumerStatefulWidget {
  final UserAsset asset;
  const _MarkAssetSoldSheet({required this.asset});

  @override
  ConsumerState<_MarkAssetSoldSheet> createState() =>
      _MarkAssetSoldSheetState();
}

class _MarkAssetSoldSheetState extends ConsumerState<_MarkAssetSoldSheet> {
  final _valueCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  late DateTime _disposedOn = DateTime.now();
  late String _currency = widget.asset.currency;
  bool _isValid = true;

  @override
  void initState() {
    super.initState();
    _valueCtrl.text = widget.asset.value.toStringAsFixed(2);
    _valueCtrl.addListener(_checkValidity);
  }

  void _checkValidity() {
    final valid = (double.tryParse(_valueCtrl.text) ?? 0) > 0;
    if (valid != _isValid) setState(() => _isValid = valid);
  }

  @override
  void dispose() {
    _valueCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      MarkAssetSoldResult(
        disposedOn: _disposedOn,
        soldValue: double.parse(_valueCtrl.text),
        soldCurrency: _currency,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final asset = widget.asset;
    final today = DateTime.now();
    final visual = AssetTypeVisual.resolve(
      asset.assetType,
      ref.watch(assetTypesProvider).maybeWhen(data: (v) => v, orElse: () => null),
    );

    return Container(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: Form(
        key: _formKey,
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
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: tintFor(
                        visual.color,
                        isDark: Theme.of(context).brightness == Brightness.dark,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      visual.icon,
                      size: 22,
                      color: visual.color,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Mark "${asset.displayName}" as sold',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: context.nc.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'It stops counting toward your net worth after the sale date, but '
                'stays in your history up to and including it. This can be undone '
                'by deleting it from the Sold list — but not un-sold.',
                style: TextStyle(
                  fontSize: 13,
                  color: context.nc.textMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              _fieldLabel(
                context,
                'SOLD FOR (${currencySymbolFor(_currency)})',
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _valueCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                validator: (v) {
                  final d = double.tryParse(v ?? '');
                  if (d == null || d <= 0) return 'Enter a valid value > 0';
                  return null;
                },
                style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: context.nc.muted,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: context.nc.negative,
                      width: 1,
                    ),
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: context.nc.negative,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, 'CURRENCY'),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: () async {
                  final picked = await showCurrencyPickerSheet(
                    context,
                    selected: _currency,
                    title: 'Sold currency',
                    subtitle: 'The currency you were paid in.',
                  );
                  if (picked != null && picked != _currency)
                    setState(() => _currency = picked);
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: context.nc.muted,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Text(
                        _currency.toUpperCase(),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: context.nc.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, 'SALE DATE'),
              const SizedBox(height: 6),
              DatePickerField(
                date: _disposedOn,
                firstDate: asset.purchaseDate ?? DateTime(2000),
                lastDate: today,
                clearable: false,
                onChanged: (d) =>
                    setState(() => _disposedOn = d ?? _disposedOn),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _isValid ? _submit : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NafiaColors.brand,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: NafiaColors.brand.withValues(
                      alpha: 0.35,
                    ),
                    disabledForegroundColor: Colors.white.withValues(
                      alpha: 0.7,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Mark as sold',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _fieldLabel(BuildContext context, String label) => Text(
  label,
  style: TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: context.nc.textMuted,
    letterSpacing: 0.8,
  ),
);
