import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/theme.dart';
import 'auth_form_parts.dart';

/// What the boxes are saying.
enum CodeInputState {
  /// Waiting for digits.
  idle,

  /// The server turned the code down: the boxes go red (and shake, on
  /// [CodeInput.shakeTick]).
  error,

  /// The code was right: the boxes light up one after another.
  success,
}

/// A one-time code, drawn as one box per digit.
///
/// Underneath it is **one** ordinary text field, laid invisibly over the
/// boxes, never a field per box: that is what lets the platform do its part —
/// iOS offers the code from Mail above the keyboard (`oneTimeCode`), a paste of
/// "482 913" lands whole (anything but digits is dropped), and backspace simply
/// works. The boxes only draw what the field holds.
///
/// [onCompleted] fires once the last digit is in, so the code is checked the
/// moment it is whole, with no button to find.
class CodeInput extends StatefulWidget {
  const CodeInput({
    super.key,
    required this.controller,
    required this.focusNode,
    this.length = 6,
    this.onCompleted,
    this.state = CodeInputState.idle,
    this.shakeTick = 0,
    this.enabled = true,
    this.blinkCaret = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int length;
  final ValueChanged<String>? onCompleted;
  final CodeInputState state;

  /// Bump to shake the boxes once — a wrong code.
  final int shakeTick;

  final bool enabled;

  /// Whether the caret in the next empty box blinks. Off under reduce-motion,
  /// and in tests.
  final bool blinkCaret;

  @override
  State<CodeInput> createState() => _CodeInputState();
}

class _CodeInputState extends State<CodeInput> with TickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  /// Drives the success wave across the boxes, left to right.
  late final AnimationController _light = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  // A timer rather than a repeating animation: between blinks nothing is
  // drawing, so a test's pumpAndSettle can still settle.
  Timer? _blink;
  bool _caretOn = true;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    widget.focusNode.addListener(_focusChanged);
    _syncBlink();
  }

  @override
  void didUpdateWidget(CodeInput old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
    if (old.focusNode != widget.focusNode) {
      old.focusNode.removeListener(_focusChanged);
      widget.focusNode.addListener(_focusChanged);
    }
    if (widget.shakeTick != old.shakeTick) _shake.forward(from: 0);
    if (widget.state == CodeInputState.success &&
        old.state != CodeInputState.success) {
      _light.forward(from: 0);
    } else if (widget.state != CodeInputState.success) {
      _light.value = 0;
    }
    _syncBlink();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    widget.focusNode.removeListener(_focusChanged);
    _blink?.cancel();
    _shake.dispose();
    _light.dispose();
    super.dispose();
  }

  String get _code => widget.controller.text;

  /// The text last seen, so a selection change (the controller notifies for
  /// those too) never re-submits a code that has not changed.
  late String _seen = widget.controller.text;

  void _changed() {
    if (_code == _seen) return;
    _seen = _code;
    // Typing again after an error restarts the caret at once, so it never
    // reads as frozen.
    _caretOn = true;
    setState(() {});
    if (_code.length == widget.length) widget.onCompleted?.call(_code);
  }

  void _focusChanged() {
    _syncBlink();
    setState(() {});
  }

  void _syncBlink() {
    final want =
        widget.blinkCaret &&
        widget.enabled &&
        widget.focusNode.hasFocus &&
        widget.state == CodeInputState.idle;
    if (want && _blink == null) {
      _blink = Timer.periodic(const Duration(milliseconds: 530), (_) {
        if (mounted) setState(() => _caretOn = !_caretOn);
      });
    } else if (!want) {
      _blink?.cancel();
      _blink = null;
      _caretOn = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final focused = widget.focusNode.hasFocus && widget.enabled;
    return Semantics(
      label: 'Verification code',
      value: '${_code.length} of ${widget.length} digits entered',
      textField: true,
      child: AnimatedBuilder(
        animation: _shake,
        builder: (context, child) {
          // A damped sine: three quick swings that settle back to centre.
          final t = _shake.value;
          final dx = _shake.isAnimating
              ? math.sin(t * math.pi * 6) * 9 * (1 - t)
              : 0.0;
          return Transform.translate(offset: Offset(dx, 0), child: child);
        },
        child: Stack(
          children: [
            // Only the boxes redraw as the success wave runs; the field under
            // them is left alone.
            AnimatedBuilder(
              animation: _light,
              builder: (context, _) => Row(
                children: [
                  for (var i = 0; i < widget.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _box(context, i, focused)),
                  ],
                ],
              ),
            ),
            // The real field, over the boxes so a tap focuses it and a long
            // press offers Paste. Invisible, not absent.
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  key: const ValueKey('code-input-field'),
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  enabled: widget.enabled,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  autocorrect: false,
                  enableSuggestions: false,
                  showCursor: false,
                  maxLength: widget.length,
                  maxLengthEnforcement: MaxLengthEnforcement.enforced,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(widget.length),
                  ],
                  style: const TextStyle(color: Colors.transparent),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    counterText: '',
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _box(BuildContext context, int i, bool focused) {
    final nc = context.nc;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final digit = i < _code.length ? _code[i] : null;
    final active =
        focused && widget.state == CodeInputState.idle && i == _code.length;

    // The success wave: each box lights a beat after the one before it.
    final lit =
        widget.state == CodeInputState.success &&
        _light.value >= (i + 1) / (widget.length + 1);

    final Color border;
    final double width;
    if (widget.state == CodeInputState.error) {
      border = nc.negative;
      width = 1.5;
    } else if (lit) {
      border = nc.positive;
      width = 1.5;
    } else if (active) {
      border = NafiaColors.brand;
      width = 1.5;
    } else if (digit != null) {
      border = isDark ? nc.textMuted : const Color(0xFFD3C5AC);
      width = 1.2;
    } else {
      border = authFieldBorder(context);
      width = 1.2;
    }

    final Color ink = switch (widget.state) {
      CodeInputState.error => nc.negative,
      CodeInputState.success when lit => nc.positive,
      _ => nc.textPrimary,
    };

    return AnimatedScale(
      scale: lit ? 1.06 : 1,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        height: 58,
        decoration: BoxDecoration(
          color: lit
              ? nc.positiveSurface.withValues(alpha: isDark ? 0.18 : 0.55)
              : (isDark ? nc.muted : Colors.white),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border, width: width),
        ),
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          switchInCurve: Curves.easeOutBack,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: 0.6, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          child: digit != null
              ? Text(
                  digit,
                  key: ValueKey('d$i$digit'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                )
              : active
              ? AnimatedOpacity(
                  key: const ValueKey('caret'),
                  opacity: _caretOn ? 1 : 0,
                  duration: const Duration(milliseconds: 120),
                  child: Container(
                    width: 2,
                    height: 24,
                    decoration: BoxDecoration(
                      color: NafiaColors.brand,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('empty')),
        ),
      ),
    );
  }
}
