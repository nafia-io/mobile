import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/theme.dart';
import '../../services/auth_flow.dart';
import 'auth_form_parts.dart';
import 'code_input.dart';
import 'moon_phase.dart';
import 'onboarding_text_styles.dart';

/// The second step of an email sign-up, in the same sheet as the first: the
/// six-digit code that proves the address, typed (or offered by iOS from Mail)
/// into [CodeInput].
///
/// The code is checked the moment the last digit is in. Everything a person
/// might wonder about is on the step itself rather than in a toast: where the
/// code went (and a way to change that), how long it lasts, what was wrong with
/// it, and when another can be sent. The crescent beside the title is the one
/// at the top of the email, so the two read as one thing.
///
/// The step owns only what it shows. The clocks it counts down to
/// ([expiresAt], [resendAt]) belong to the screen, which keeps them across a
/// trip back to the form, and [onSubmit] / [onResend] do the talking.
class EmailCodeStep extends StatefulWidget {
  const EmailCodeStep({
    super.key,
    required this.email,
    required this.expiresAt,
    required this.resendAt,
    required this.onSubmit,
    required this.onResend,
    required this.onBack,
    this.codeLength = 6,
    this.blinkCaret = true,
    this.now = DateTime.now,
  });

  final String email;
  final int codeLength;

  /// When the code stops working — after this the boxes close and only a new
  /// code helps.
  final DateTime expiresAt;

  /// When another code may be asked for.
  final DateTime resendAt;

  /// Creates the account with the code. An [AuthSucceeded] lights the boxes;
  /// the screen moves on by itself.
  final Future<AuthOutcome> Function(String code) onSubmit;

  /// Sends a new code. On [CodeSent] the screen moves [expiresAt]/[resendAt].
  final Future<CodeRequestOutcome> Function() onResend;

  /// Back to the email and password — the chevron, and "Change".
  final VoidCallback onBack;

  final bool blinkCaret;

  /// The clock the countdowns read; injected in tests.
  final DateTime Function() now;

  @override
  State<EmailCodeStep> createState() => _EmailCodeStepState();
}

enum _Tone { info, error, success }

class _EmailCodeStepState extends State<EmailCodeStep> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  Timer? _tick;
  CodeInputState _state = CodeInputState.idle;
  int _shakeTick = 0;
  bool _busy = false;
  bool _resending = false;

  /// The code was burned (too many tries) — only a new one helps.
  bool _burned = false;

  /// The server said to wait (the account's hourly lock, or the address's code
  /// cap): no new code is offered before this, whatever [EmailCodeStep.resendAt] says.
  DateTime? _waitUntil;

  String? _message;
  _Tone _tone = _Tone.info;

  /// An info message ("We sent a new code") gives way to the countdown after
  /// this; errors stay until the person types.
  DateTime? _messageUntil;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_typed);
    // One tick a second redraws the countdowns. A plain timer: between ticks
    // nothing animates, so the page still settles.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    // Straight into the boxes: the person is here to type a code. Moving focus
    // from the password field in the same frame keeps the keyboard up rather
    // than dropping it and raising it again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _controller.removeListener(_typed);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _expired => !widget.now().isBefore(widget.expiresAt);

  Duration get _resendIn {
    final until = _waitUntil;
    final at = until != null && until.isAfter(widget.resendAt)
        ? until
        : widget.resendAt;
    final left = at.difference(widget.now());
    return left.isNegative ? Duration.zero : left;
  }

  void _typed() {
    // The first digit after a wrong code clears what was said about it.
    if (_controller.text.isNotEmpty && _tone == _Tone.error && !_burned) {
      setState(() {
        _message = null;
        _state = CodeInputState.idle;
      });
    } else {
      setState(() {});
    }
  }

  void _say(String message, _Tone tone, {Duration? forAbout}) {
    _message = message;
    _tone = tone;
    _messageUntil = forAbout == null ? null : widget.now().add(forAbout);
  }

  Future<void> _submit([String? typed]) async {
    final code = typed ?? _controller.text;
    if (_busy ||
        _burned ||
        _expired ||
        _state == CodeInputState.success ||
        code.length != widget.codeLength) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    final outcome = await widget.onSubmit(code);
    if (!mounted) return;
    switch (outcome) {
      case AuthSucceeded():
        unawaited(HapticFeedback.successNotification());
        _focus.unfocus();
        setState(() {
          _state = CodeInputState.success;
          _say('Email confirmed', _Tone.success);
        });
      case AuthCodeRejected(:final reason, :final message, :final retryAfter):
        unawaited(HapticFeedback.errorNotification());
        setState(() {
          _busy = false;
          _state = CodeInputState.error;
          _shakeTick++;
          _burned = reason != CodeRejection.invalid;
          if (retryAfter != null) _waitUntil = widget.now().add(retryAfter);
          _say(message, _Tone.error);
        });
        // Let the shake be seen on the wrong digits, then clear them for the
        // next try — the message stays until the person types.
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (!mounted) return;
        if (_burned) {
          _focus.unfocus();
        } else {
          _controller.clear();
          setState(() => _state = CodeInputState.idle);
          _focus.requestFocus();
        }
      case AuthFailed(:final message):
        setState(() {
          _busy = false;
          _say(message, _Tone.error);
        });
      // Verifying never asks for another code; if it ever did, stay put.
      case AuthVerificationRequired():
      case AuthCancelled():
        setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_resending || _busy) return;
    setState(() => _resending = true);
    final outcome = await widget.onResend();
    if (!mounted) return;
    switch (outcome) {
      case CodeSent():
        unawaited(HapticFeedback.selectionClick());
        _controller.clear();
        setState(() {
          _resending = false;
          _burned = false;
          _state = CodeInputState.idle;
          _say(
            'New code sent. Only the newest one works.',
            _Tone.info,
            forAbout: const Duration(seconds: 5),
          );
        });
        _focus.requestFocus();
      case CodeNotSent(:final message, :final retryAfter):
        setState(() {
          _resending = false;
          if (retryAfter != null) _waitUntil = widget.now().add(retryAfter);
          _say(message, _Tone.error);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final expired = _expired;
    final complete = _controller.text.length == widget.codeLength;
    final success = _state == CodeInputState.success;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back',
              onPressed: _busy || success ? null : widget.onBack,
              style: IconButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: nc.muted,
              ),
              icon: Icon(
                Icons.chevron_left_rounded,
                size: 26,
                color: nc.textPrimary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  Text(
                    'Check your email',
                    style: OnboardingText.headline(
                      fontSize: 22,
                    ).copyWith(color: nc.textPrimary, height: 1.15),
                  ),
                  // The email's own crescent — a beginning.
                  const MoonPhase(
                    fullness: 0.24,
                    size: 18,
                    lit: NafiaColors.gold,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SentTo(
          email: widget.email,
          codeLength: widget.codeLength,
          onChange: _busy || success ? null : widget.onBack,
        ),
        const SizedBox(height: 16),
        CodeInput(
          controller: _controller,
          focusNode: _focus,
          length: widget.codeLength,
          state: _state,
          shakeTick: _shakeTick,
          enabled: !_busy && !_burned && !expired && !success,
          blinkCaret: widget.blinkCaret,
          onCompleted: _submit,
        ),
        const SizedBox(height: 10),
        _StatusLine(child: _status(context, expired: expired)),
        const SizedBox(height: 14),
        AuthPrimaryButton(
          onPressed: complete && !_burned && !expired && !_busy && !success
              ? _submit
              : null,
          isLoading: _busy,
          label: 'Confirm email',
        ),
        const SizedBox(height: 4),
        _resendRow(context, highlight: _burned || expired),
      ],
    );
  }

  /// One line under the boxes: what was said about the code, or how long it
  /// has left.
  Widget _status(BuildContext context, {required bool expired}) {
    final nc = context.nc;
    final until = _messageUntil;
    final message = until != null && widget.now().isAfter(until)
        ? null
        : _message;
    if (message != null) {
      final (icon, color) = switch (_tone) {
        _Tone.error => (Icons.error_outline_rounded, nc.negative),
        _Tone.success => (Icons.check_circle_rounded, nc.positive),
        _Tone.info => (Icons.mark_email_read_outlined, NafiaColors.brand),
      };
      return _line(
        key: ValueKey('m:$message'),
        icon: icon,
        color: color,
        text: message,
      );
    }
    if (expired) {
      return _line(
        key: const ValueKey('expired'),
        icon: Icons.timer_off_outlined,
        color: nc.negative,
        text: 'This code has expired. Send yourself a new one.',
      );
    }
    final left = widget.expiresAt.difference(widget.now());
    return _line(
      // One key for the whole countdown, so a tick changes the digits in place
      // rather than cross-fading the line every second.
      key: const ValueKey('countdown'),
      icon: Icons.schedule_rounded,
      color: nc.textMuted,
      text: 'Code expires in ${_clock(left)}',
    );
  }

  Widget _line({
    required Key key,
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Row(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
              height: 1.3,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _resendRow(BuildContext context, {required bool highlight}) {
    final nc = context.nc;
    final muted = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: nc.textSecondary,
    );
    final wait = _resendIn;
    final Widget child;
    if (_resending) {
      child = Row(
        key: const ValueKey('sending'),
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: nc.textSecondary,
            ),
          ),
          const SizedBox(width: 8),
          Text('Sending a new code…', style: muted),
        ],
      );
    } else if (wait > Duration.zero) {
      child = Padding(
        key: const ValueKey('wait'),
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text(
          "Didn't get it? Check spam, or resend in ${_clock(wait)}",
          textAlign: TextAlign.center,
          style: muted.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
    } else {
      child = Row(
        key: ValueKey('resend:$highlight'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!highlight) Text("Didn't get it?", style: muted),
          TextButton(
            onPressed: _busy ? null : _resend,
            style: TextButton.styleFrom(
              foregroundColor: NafiaColors.brand,
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(
              'Send a new code',
              style: TextStyle(
                fontSize: highlight ? 15 : 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    }
    return Center(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: child,
      ),
    );
  }

  static String _clock(Duration d) {
    final s = d.isNegative ? 0 : (d.inMilliseconds / 1000).ceil();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

/// "Enter the 6-digit code we sent to amina@… · Change".
class _SentTo extends StatelessWidget {
  const _SentTo({
    required this.email,
    required this.codeLength,
    required this.onChange,
  });

  final String email;
  final int codeLength;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Enter the $codeLength-digit code we sent to',
          style: TextStyle(fontSize: 14, color: nc.textSecondary, height: 1.4),
        ),
        Row(
          children: [
            Flexible(
              child: Text(
                email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: nc.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(width: 4),
            TextButton(
              onPressed: onChange,
              style: TextButton.styleFrom(
                foregroundColor: NafiaColors.brand,
                minimumSize: const Size(44, 32),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: const Text(
                'Change',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The status line under the boxes changes in place: the new message rises in
/// as the old one fades, at a fixed height so nothing below it jumps.
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 34),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topLeft,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.4),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: child,
      ),
    );
  }
}
