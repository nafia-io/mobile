import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../utils/currency_format.dart';
import 'currency_picker_sheet.dart';
import 'tap_scale_button.dart';

/// How an [AmountInput] is drawn.
enum AmountInputStyle {
  /// The one big number a screen is about (a goal's target, a donation): centred, in the display
  /// face, on the page itself with no box around it, and a hairline under it that turns brand when
  /// typing. The text shrinks a little as digits are added so it never runs out of room.
  hero,

  /// A labelled-by-the-caller field in a form: the app's filled, borderless input with the
  /// currency symbol in front.
  field,

  /// A big number that sits inside something else (a card with its own heading): left-aligned, in
  /// the same face as [hero], with no underline.
  inline,
}

/// Every place the app asks for an amount of money goes through this, so they all behave alike:
/// one set of rules for what can be typed, one place the currency symbol goes, one look.
///
/// - Digits and a single decimal point only, two decimals by default ([maxDecimals]). A decimal
///   comma (what some keyboards offer) is read as a point, and a pasted "1,200.50" as 1200.5.
/// - The number reported through [onChanged] is a `double?` (null while empty or not a number);
///   the text itself is available from [controller] for callers that already keep one.
/// - A currency is shown as a symbol in front of the number. Pass [onCurrencyChanged] to make it
///   choosable: a small chip ("USD ▾") opens the app's currency sheet, and the field keeps the
///   keyboard up afterwards.
///
/// The field never draws its own background in [AmountInputStyle.hero]: the app theme fills every
/// text field, and a fill on a field that is as wide as its number grows and shrinks with every
/// keystroke.
class AmountInput extends StatefulWidget {
  /// The ISO code of the money this is. Null for a bare number with no one currency (a rule's
  /// threshold, "in each transaction's own currency"): no symbol, and no chip.
  final String? currencyCode;
  final AmountInputStyle style;

  /// Seeds the text once, and follows later changes made from outside (a suggested figure) without
  /// disturbing what the user is typing. Ignored when a [controller] is given.
  final double? initial;
  final TextEditingController? controller;
  final ValueChanged<double?>? onChanged;

  /// Makes the currency choosable. Called with the ISO code picked in the sheet.
  final ValueChanged<String>? onCurrencyChanged;

  /// Codes the sheet is limited to (what the server can convert); empty means no limit.
  final List<String> supportedCurrencies;
  final String currencyPickerTitle;
  final String currencyPickerSubtitle;

  final String? hint;
  final String? helperText;
  final String? errorText;

  /// Draws the error outline without a message, for a field too narrow to carry one.
  final bool invalid;

  /// Form validation, given the parsed number. Return the message to show, or null when fine.
  final String? Function(double? value)? validator;
  final bool autofocus;
  final bool enabled;
  final VoidCallback? onSubmitted;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;
  final Key? fieldKey;
  final int maxDecimals;

  /// The colour of the focus ring / caret / underline. Defaults to the app's brand accent.
  final Color? accent;

  /// [AmountInputStyle.field] only: a smaller field for a row in a list.
  final bool compact;

  /// Overrides the number's size in [AmountInputStyle.hero] and [AmountInputStyle.inline].
  final double? fontSize;

  const AmountInput({
    super.key,
    this.currencyCode,
    this.style = AmountInputStyle.field,
    this.initial,
    this.controller,
    this.onChanged,
    this.onCurrencyChanged,
    this.supportedCurrencies = const [],
    this.currencyPickerTitle = 'Currency',
    this.currencyPickerSubtitle = 'The currency this amount is in.',
    this.hint,
    this.helperText,
    this.errorText,
    this.invalid = false,
    this.validator,
    this.autofocus = false,
    this.enabled = true,
    this.onSubmitted,
    this.textInputAction,
    this.focusNode,
    this.fieldKey,
    this.maxDecimals = 2,
    this.accent,
    this.compact = false,
    this.fontSize,
  });

  /// The number in [text], or null when it is empty or not one. Understands what
  /// [AmountTextFormatter] lets through, and a decimal comma.
  static double? parse(String? text) {
    final t = normalise(text ?? '');
    if (t.isEmpty || t == '.') return null;
    return double.tryParse(t);
  }

  /// [value] as the text a field shows: no trailing ".0", at most [maxDecimals] places.
  static String format(double? value, {int maxDecimals = 2}) {
    if (value == null) return '';
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    var s = value.toStringAsFixed(maxDecimals);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    return s;
  }

  /// Digits and at most one point. A lone comma followed by one or two digits is a decimal comma;
  /// any other comma is grouping and dropped.
  static String normalise(String raw) {
    var s = raw.replaceAll(RegExp(r'[^0-9.,]'), '');
    if (s.contains('.')) {
      s = s.replaceAll(',', '');
    } else if (s.contains(',')) {
      final parts = s.split(',');
      final decimalComma = parts.length == 2 && parts[1].isNotEmpty && parts[1].length <= 2;
      s = decimalComma ? '${parts[0]}.${parts[1]}' : parts.join();
    }
    final dot = s.indexOf('.');
    if (dot >= 0) s = s.substring(0, dot + 1) + s.substring(dot + 1).replaceAll('.', '');
    return s;
  }

  @override
  State<AmountInput> createState() => _AmountInputState();
}

class _AmountInputState extends State<AmountInput> {
  late final TextEditingController _controller;
  late final bool _ownsController;
  late final FocusNode _focus;
  late final bool _ownsFocus;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController(text: AmountInput.format(widget.initial, maxDecimals: widget.maxDecimals));
    _ownsFocus = widget.focusNode == null;
    _focus = widget.focusNode ?? FocusNode();
    _controller.addListener(_rebuild);
    _focus.addListener(_rebuild);
  }

  @override
  void didUpdateWidget(AmountInput old) {
    super.didUpdateWidget(old);
    // A figure set from outside is written into the field; what the user is typing is not, or the
    // caret would jump on every keystroke.
    if (_ownsController && widget.initial != old.initial && widget.initial != AmountInput.parse(_controller.text)) {
      _controller.text = AmountInput.format(widget.initial, maxDecimals: widget.maxDecimals);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_rebuild);
    _focus.removeListener(_rebuild);
    if (_ownsController) _controller.dispose();
    if (_ownsFocus) _focus.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _pickCurrency() async {
    final current = widget.currencyCode;
    if (current == null) return;
    final picked = await showCurrencyPickerSheet(
      context,
      selected: current,
      supported: widget.supportedCurrencies,
      title: widget.currencyPickerTitle,
      subtitle: widget.currencyPickerSubtitle,
    );
    if (!mounted) return;
    if (picked != null && picked != current) widget.onCurrencyChanged?.call(picked);
    // The sheet took the keyboard down with it: bring it back to the number.
    if (widget.autofocus || picked != null) _focus.requestFocus();
  }

  void _changed(String text) => widget.onChanged?.call(AmountInput.parse(text));

  /// The text field itself: a [TextFormField] when there is something to validate, a plain
  /// [TextField] (carrying [AmountInput.fieldKey]) when there is not.
  Widget _input({
    required TextStyle style,
    required InputDecoration decoration,
    required Color cursorColor,
    double? cursorWidth,
    TextAlign textAlign = TextAlign.start,
    TextInputAction? textInputAction,
  }) {
    const keyboard = TextInputType.numberWithOptions(decimal: true);
    final submit = widget.onSubmitted;
    final validator = widget.validator;
    if (validator != null) {
      return TextFormField(
        key: widget.fieldKey,
        controller: _controller,
        focusNode: _focus,
        autofocus: widget.autofocus,
        enabled: widget.enabled,
        textAlign: textAlign,
        keyboardType: keyboard,
        textInputAction: textInputAction,
        inputFormatters: _formatters,
        cursorColor: cursorColor,
        cursorWidth: cursorWidth ?? 2.0,
        onChanged: _changed,
        onFieldSubmitted: submit == null ? null : (_) => submit(),
        validator: (t) => validator(AmountInput.parse(t)),
        style: style,
        decoration: decoration,
      );
    }
    return TextField(
      key: widget.fieldKey,
      controller: _controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      textAlign: textAlign,
      keyboardType: keyboard,
      textInputAction: textInputAction,
      inputFormatters: _formatters,
      cursorColor: cursorColor,
      cursorWidth: cursorWidth ?? 2.0,
      onChanged: _changed,
      onSubmitted: submit == null ? null : (_) => submit(),
      style: style,
      decoration: decoration,
    );
  }

  List<TextInputFormatter> get _formatters => [AmountTextFormatter(maxDecimals: widget.maxDecimals)];

  @override
  Widget build(BuildContext context) => switch (widget.style) {
    AmountInputStyle.field => _buildField(context),
    AmountInputStyle.hero => _buildBig(context, centred: true),
    AmountInputStyle.inline => _buildBig(context, centred: false),
  };

  // ── field ──────────────────────────────────────────────────────────────────────────────────

  Widget _buildField(BuildContext context) {
    final nc = context.nc;
    final accent = widget.accent ?? NafiaColors.brand;
    final size = widget.compact ? 14.0 : 18.0;
    final code = widget.currencyCode;
    final symbol = code == null ? null : '${currencySymbolFor(code)} ';
    final pad = widget.compact
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 12)
        : const EdgeInsets.symmetric(horizontal: 18, vertical: 16);
    final radius = BorderRadius.circular(widget.compact ? 12 : 14);
    OutlineInputBorder border(Color? c, [double w = 1.5]) =>
        OutlineInputBorder(borderRadius: radius, borderSide: c == null ? BorderSide.none : BorderSide(color: c, width: w));
    return _input(
      cursorColor: accent,
      textInputAction: widget.textInputAction,
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: nc.textPrimary, letterSpacing: -0.3),
      decoration: InputDecoration(
        hintText: widget.hint ?? '0',
        hintStyle: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: nc.textMuted),
        helperText: widget.helperText,
        helperStyle: TextStyle(fontSize: 11, color: nc.textMuted),
        errorText: widget.errorText,
        errorStyle: TextStyle(fontSize: 12, color: nc.negative),
        isDense: widget.compact,
        filled: true,
        fillColor: nc.muted,
        contentPadding: pad,
        prefixIcon: symbol == null
            ? null
            : Padding(
                padding: EdgeInsets.only(left: pad.horizontal / 2),
                child: Text(symbol, style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: nc.textMuted)),
              ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        suffixIcon: widget.onCurrencyChanged == null || code == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _CurrencyChip(code: code, onTap: _pickCurrency),
              ),
        suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        border: border(null),
        enabledBorder: widget.invalid ? border(nc.negative, 1) : border(null),
        disabledBorder: border(null),
        focusedBorder: border(accent),
        errorBorder: border(nc.negative, 1),
        focusedErrorBorder: border(nc.negative),
      ),
    );
  }

  // ── hero / inline ──────────────────────────────────────────────────────────────────────────

  /// The text gets smaller in steps as it gets longer, so a long number stays on screen.
  double _sizeFor(int length, double base) {
    final steps = length <= 7 ? 1.0 : length <= 9 ? 0.82 : length <= 11 ? 0.66 : 0.54;
    return base * steps;
  }

  Widget _buildBig(BuildContext context, {required bool centred}) {
    final nc = context.nc;
    final accent = widget.accent ?? nc.brandAccent;
    final base = widget.fontSize ?? (centred ? 64.0 : 28.0);
    final size = _sizeFor(_controller.text.length, base);
    final hasValue = _controller.text.isNotEmpty;
    final hasError = widget.errorText != null;
    final style = NafiaNumberText.style(fontSize: size, color: nc.textPrimary, height: 1.1, letterSpacing: centred ? -1 : -0.5);
    final symbolStyle = NafiaNumberText.style(
      fontSize: size * 0.55,
      color: hasValue ? nc.textPrimary : nc.textMuted,
      height: 1.1,
    );
    // No fill, no border, no padding: the theme's filled field is switched off outright. A fill
    // here would be as wide as the number and grow with it.
    final field = _input(
      textAlign: centred ? TextAlign.center : TextAlign.start,
      textInputAction: widget.textInputAction ?? (widget.onSubmitted == null ? null : TextInputAction.done),
      cursorColor: accent,
      cursorWidth: centred ? 3 : 2,
      style: style,
      decoration: InputDecoration(
        hintText: widget.hint ?? '0',
        hintStyle: style.copyWith(color: nc.textMuted.withValues(alpha: 0.5)),
        filled: false,
        fillColor: Colors.transparent,
        isDense: true,
        isCollapsed: true,
        contentPadding: EdgeInsets.zero,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        errorStyle: const TextStyle(height: 0, fontSize: 0),
      ),
    );
    final number = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (widget.currencyCode != null) ...[
          Text(currencySymbolFor(widget.currencyCode), style: symbolStyle),
          SizedBox(width: centred ? 6 : 4),
        ],
        Flexible(
          child: IntrinsicWidth(
            // Wide enough for the "0" hint when empty, so the row does not collapse to a sliver.
            child: ConstrainedBox(constraints: BoxConstraints(minWidth: size * 0.6), child: field),
          ),
        ),
      ],
    );
    if (!centred) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [number, if (hasError) _message(widget.errorText!, nc.negative)],
      );
    }
    final lineColor = hasError ? nc.negative : (_focus.hasFocus ? accent : nc.border);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(child: number),
        const SizedBox(height: 10),
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 240,
          height: 2,
          decoration: BoxDecoration(color: lineColor, borderRadius: BorderRadius.circular(1)),
        ),
        const SizedBox(height: 14),
        if (widget.currencyCode != null && widget.onCurrencyChanged != null)
          _CurrencyChip(code: widget.currencyCode!, onTap: _pickCurrency, large: true)
        else if (widget.currencyCode != null)
          Text(
            widget.currencyCode!.toUpperCase(),
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: nc.textMuted, letterSpacing: 1.4),
          ),
        if (hasError) _message(widget.errorText!, nc.negative),
        if (!hasError && widget.helperText != null) _message(widget.helperText!, nc.textMuted),
      ],
    );
  }

  Widget _message(String text, Color color) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: color)),
  );
}

/// "USD ▾": the currency, and the way to change it.
class _CurrencyChip extends StatelessWidget {
  final String code;
  final VoidCallback onTap;
  final bool large;
  const _CurrencyChip({required this.code, required this.onTap, this.large = false});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: 'Currency ${code.toUpperCase()}, change',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.fromLTRB(large ? 14 : 10, large ? 8 : 6, large ? 10 : 6, large ? 8 : 6),
          decoration: BoxDecoration(
            color: large ? nc.muted : nc.surface,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                code.toUpperCase(),
                style: TextStyle(fontSize: large ? 13 : 12, fontWeight: FontWeight.w700, color: nc.textPrimary, letterSpacing: 0.4),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, size: large ? 18 : 16, color: nc.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// What may be typed into an [AmountInput]: digits and one point, [maxDecimals] places, no leading
/// zeros. A decimal comma becomes a point; grouping commas are dropped. The caret stays where the
/// user put it, less whatever was removed before it.
class AmountTextFormatter extends TextInputFormatter {
  final int maxDecimals;
  const AmountTextFormatter({this.maxDecimals = 2});

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var s = AmountInput.normalise(newValue.text);
    final dot = s.indexOf('.');
    var whole = dot < 0 ? s : s.substring(0, dot);
    var frac = dot < 0 ? '' : s.substring(dot + 1);
    if (frac.length > maxDecimals) frac = frac.substring(0, maxDecimals);
    whole = whole.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    s = maxDecimals == 0 || dot < 0 ? whole : '$whole.$frac';
    if (s == newValue.text) return newValue;
    final removed = newValue.text.length - s.length;
    final caret = (newValue.selection.end - removed).clamp(0, s.length);
    return TextEditingValue(text: s, selection: TextSelection.collapsed(offset: caret));
  }
}
