import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/theme.dart';
import '../../models/tax_receipt.dart';
import '../tap_scale_button.dart';
import 'country_flag.dart';

/// A filled text field in the donor-details form's own style: roomy, with a caption above it.
class DonorField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputAction action;
  final TextCapitalization capitalization;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;
  final String? errorText;
  final List<TextInputFormatter>? formatters;
  final TextInputType? keyboardType;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final FocusNode? focusNode;

  const DonorField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.action = TextInputAction.next,
    this.capitalization = TextCapitalization.words,
    this.onChanged,
    this.onSubmitted,
    this.maxLength,
    this.errorText,
    this.formatters,
    this.keyboardType,
    this.autofocus = false,
    this.autofillHints,
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text(
            label.toUpperCase(),
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: nc.textMuted),
          ),
        ),
        TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: autofocus,
          textCapitalization: capitalization,
          textInputAction: action,
          keyboardType: keyboardType,
          maxLength: maxLength,
          autofillHints: autofillHints,
          inputFormatters: formatters,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          cursorColor: nc.brandAccent,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: nc.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            counterText: '',
            errorText: errorText,
            filled: true,
            fillColor: nc.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: nc.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: nc.brandAccent, width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: nc.negative),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: nc.negative, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

/// A field that opens a picker instead of a keyboard (province / state).
class DonorPickerField extends StatelessWidget {
  final String label;
  final String? value;
  final String placeholder;
  final VoidCallback onTap;
  final String? errorText;

  const DonorPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.placeholder,
    required this.onTap,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text(
            label.toUpperCase(),
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: nc.textMuted),
          ),
        ),
        Semantics(
          button: true,
          label: '$label: ${value ?? placeholder}',
          excludeSemantics: true,
          child: TapScaleButton(
            onTap: onTap,
            child: Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: nc.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: errorText == null ? nc.border : nc.negative),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value ?? placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: value == null ? nc.textMuted : nc.textPrimary,
                      ),
                    ),
                  ),
                  Icon(Icons.keyboard_arrow_down_rounded, color: nc.textMuted),
                ],
              ),
            ),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 6),
            child: Text(errorText!, style: TextStyle(fontSize: 12, color: nc.negative)),
          ),
      ],
    );
  }
}

/// One address suggestion: the street on top, the rest below.
class AddressSuggestionRow extends StatelessWidget {
  final AddressSuggestion suggestion;
  final VoidCallback onTap;
  final bool last;

  const AddressSuggestionRow({super.key, required this.suggestion, required this.onTap, this.last = false});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: '${suggestion.primary}, ${suggestion.secondary}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: nc.border)),
          ),
          child: Row(
            children: [
              Icon(Icons.location_on_outlined, size: 20, color: nc.textMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      suggestion.primary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: nc.textPrimary),
                    ),
                    if (suggestion.secondary.isNotEmpty)
                      Text(
                        suggestion.secondary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: nc.textSecondary),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The address once it is chosen and checked: how it will print on a receipt, with a clear
/// "Verified" mark — this is the thing that tells the donor the address is real.
class ConfirmedAddressCard extends StatelessWidget {
  final PostalAddress address;
  final VoidCallback onChange;
  final bool verified;

  /// What the badge says. "Address verified" is a claim only a real lookup can make; an address the
  /// donor typed and we checked the shape of says "checked".
  final String verifiedLabel;

  const ConfirmedAddressCard({
    super.key,
    required this.address,
    required this.onChange,
    this.verified = true,
    this.verifiedLabel = 'Address verified',
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      key: const Key('address-confirmed'),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: verified ? nc.positive.withValues(alpha: 0.45) : nc.border, width: verified ? 1.5 : 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: CountryFlag(country: address.country, width: 24)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (verified)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Icon(Icons.verified_rounded, size: 15, color: nc.positive),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            verifiedLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: nc.positive),
                          ),
                        ),
                      ],
                    ),
                  ),
                Text(
                  address.streetLine,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: nc.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  '${address.cityLine} · ${TaxReceiptInfo.countryNameFor(address.country)}',
                  style: TextStyle(fontSize: 13, height: 1.35, color: nc.textSecondary),
                ),
              ],
            ),
          ),
          TextButton(
            key: const Key('address-change'),
            onPressed: onChange,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }
}

/// Keeps a postal code in its printed shape as it is typed: "m5v3l9" becomes "M5V 3L9" and
/// "021391234" becomes "02139-1234". Nothing the donor typed is lost; the server still decides.
class PostalCodeFormatter extends TextInputFormatter {
  final String country;

  const PostalCodeFormatter(this.country);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = format(newValue.text);
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }

  String format(String raw) {
    if (country == 'CA') {
      final c = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
      final t = c.length > 6 ? c.substring(0, 6) : c;
      return t.length > 3 ? '${t.substring(0, 3)} ${t.substring(3)}' : t;
    }
    final d = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final t = d.length > 9 ? d.substring(0, 9) : d;
    return t.length > 5 ? '${t.substring(0, 5)}-${t.substring(5)}' : t;
  }
}
