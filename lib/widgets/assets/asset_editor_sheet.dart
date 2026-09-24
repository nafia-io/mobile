import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import '../../config/theme.dart';
import '../../models/user_asset.dart';
import '../../providers/asset_types_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/data_refresh.dart';
import '../../providers/user_assets_provider.dart';
import '../../utils/category_color.dart';
import '../../utils/currency_format.dart';
import '../currency_picker_sheet.dart';
import '../date_picker_field.dart';
import '../top_toast.dart';

/// Create (when [asset] is null) or edit an existing manual asset. Modelled
/// on the Amanah record sheet: does its own save (through
/// [userAssetsProvider]) and, on success, sweeps every net-worth-derived
/// provider ([DataRefreshNotifier.refreshForAssetChanged]) before popping
/// `true` — a manual asset changes Home's hero, the Accounts hero, and the
/// trend chart the moment it's saved, unlike an Amanah record.
///
/// The **type** and **currency** are fixed at creation (like Amanah's own
/// currency) and not editable afterward — [type] is required for a new asset,
/// ignored (the existing row's own type is kept) when [asset] is set.
Future<bool?> showAssetEditorSheet(
  BuildContext context, {
  required AssetType type,
  UserAsset? asset,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Consumer(
      builder: (_, ref, _) => _AssetEditorSheet(
        type: asset?.assetType ?? type,
        existing: asset,
        currency: asset?.currency ?? ref.watch(primaryCurrencyProvider),
      ),
    ),
  );
}

class _AssetEditorSheet extends ConsumerStatefulWidget {
  final AssetType type;
  final UserAsset? existing;
  final String currency;
  const _AssetEditorSheet({
    required this.type,
    this.existing,
    required this.currency,
  });

  @override
  ConsumerState<_AssetEditorSheet> createState() => _AssetEditorSheetState();
}

class _AssetEditorSheetState extends ConsumerState<_AssetEditorSheet> {
  final _labelCtrl = TextEditingController();
  final _valueCtrl = TextEditingController();
  DateTime? _purchaseDate;
  late String _currency = widget.currency;
  bool _saving = false;
  bool _isValid = false;
  final _formKey = GlobalKey<FormState>();

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final a = widget.existing;
    if (a != null) {
      _labelCtrl.text = a.label ?? '';
      _valueCtrl.text = a.value.toStringAsFixed(2);
      _purchaseDate = a.purchaseDate;
    }
    _valueCtrl.addListener(_checkValidity);
    _checkValidity();
  }

  void _checkValidity() {
    final valid = (double.tryParse(_valueCtrl.text) ?? 0) > 0;
    if (valid != _isValid) setState(() => _isValid = valid);
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _valueCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    final label = _labelCtrl.text.trim();
    final value = double.parse(_valueCtrl.text);
    bool ok;
    if (_isEdit) {
      ok = await ref
          .read(userAssetsProvider.notifier)
          .update(
            widget.existing!.id,
            assetType: widget.type,
            label: label.isEmpty ? null : label,
            value: value,
            purchaseDate: _purchaseDate,
          );
    } else {
      final created = await ref
          .read(userAssetsProvider.notifier)
          .create(
            assetType: widget.type,
            label: label.isEmpty ? null : label,
            value: value,
            purchaseDate: _purchaseDate,
            currency: _currency,
          );
      ok = created != null;
    }
    if (!mounted) return;
    if (ok) {
      // Fire-and-forget: the sheet closes immediately, the caller's toast
      // doesn't need to wait on Home/Accounts refreshing behind it.
      unawaited(
        ref.read(dataRefreshProvider.notifier).refreshForAssetChanged(),
      );
      Navigator.of(context).pop(true);
    } else {
      setState(() => _saving = false);
      showTopToast(
        context,
        message: _isEdit
            ? "Couldn't save the asset."
            : "Couldn't add the asset.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final today = DateTime.now();
    final visual = AssetTypeVisual.resolve(
      widget.type,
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
                      _isEdit
                          ? 'Edit ${visual.longName}'
                          : 'Add ${visual.longName}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: context.nc.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _fieldLabel(context, 'LABEL (OPTIONAL)'),
              const SizedBox(height: 6),
              _textField(controller: _labelCtrl, hint: visual.longName),
              const SizedBox(height: 16),
              if (!_isEdit) ...[
                _fieldLabel(context, 'CURRENCY'),
                const SizedBox(height: 6),
                _CurrencyField(
                  code: _currency,
                  onTap: () async {
                    final picked = await showCurrencyPickerSheet(
                      context,
                      selected: _currency,
                      title: 'Asset currency',
                      subtitle:
                          'The currency this value is in. It\'s recorded as-is and shown '
                          'converted to your reporting currency where possible.',
                    );
                    if (picked != null && picked != _currency)
                      setState(() => _currency = picked);
                  },
                ),
                const SizedBox(height: 16),
              ],
              _fieldLabel(context, 'VALUE (${currencySymbolFor(_currency)})'),
              const SizedBox(height: 6),
              _textField(
                controller: _valueCtrl,
                hint: '0.00',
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
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, 'PURCHASE DATE (OPTIONAL)'),
              const SizedBox(height: 6),
              DatePickerField(
                date: _purchaseDate,
                lastDate: today,
                onChanged: (d) => setState(() => _purchaseDate = d),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: (_saving || !_isValid) ? null : _submit,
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
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          _isEdit ? 'Save Changes' : 'Add Asset',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: context.nc.textMuted, fontSize: 15),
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
          borderSide: BorderSide(color: context.nc.negative, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: context.nc.negative, width: 1.5),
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

/// A read-only, field-styled row that opens the currency picker on tap —
/// same idiom as the Amanah record sheet's own `_CurrencyField`.
class _CurrencyField extends StatelessWidget {
  final String code;
  final VoidCallback onTap;
  const _CurrencyField({required this.code, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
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
              code.toUpperCase(),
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
    );
  }
}
