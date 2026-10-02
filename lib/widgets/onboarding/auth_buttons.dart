import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart'
    show AppleLogoPainter;

import '../../config/theme.dart';
import '../top_toast.dart';

/// The sign-in buttons, shared by the tour's last page and the login screen.
///
/// Design source: the "Auth button" component set in the Figma file (see
/// CLAUDE.md). **One shape, three providers**: every button is [kAuthButtonHeight]
/// tall with [kAuthButtonRadius] corners, [kAuthButtonPadding] at the sides, a
/// [kAuthIconSize] icon slot, [kAuthIconGap] before the label and a
/// [kAuthLabelSize] / Medium label — so the row reads as one set, and none is
/// less prominent than another. What differs is only what each provider insists
/// on: its fill and outline, its logo, its typeface.
///
/// **The artwork is the providers' own, not ours.** The Apple mark is the
/// `sign_in_with_apple` package's [AppleLogoPainter] (Apple permits only its own
/// logo); the Google "G" is the `sign_in_button` package's asset. The *button*
/// around them is drawn here, because neither package's button can be given a
/// 16px label at this height (Apple's sets the title at 43% of the height, so a
/// 52px button would get a 22px title). Branding rules per provider are easy to
/// get subtly wrong, so keep to these:
///
///  - Apple: black on a light background, white on a dark one — never black on
///    dark (`onDark`). SF Pro for the label.
///  - Google: white fill, `#1F1F1F` Roboto Medium, the standard-colour "G", and
///    Google's `#747775` 1px hairline on a light background so it doesn't vanish
///    against the cream sheet (the tour's blue needs none).
///  - Wording is "Continue with …", one of the three each provider allows.
const double kAuthButtonHeight = 52;

/// The corner radius every auth button shares — one value on the login screen and
/// on the tour, so the same button never changes shape between them.
const double kAuthButtonRadius = 14;

/// The label size every button uses; the three sit at the same size and weight
/// (Medium) in their own typefaces.
const double kAuthLabelSize = 16;

/// Side padding, icon slot and the gap between icon and label — identical on all.
const double kAuthButtonPadding = 16;
const double kAuthIconSize = 22;
const double kAuthIconGap = 10;

/// The gap between two stacked auth buttons.
const double kAuthButtonGap = 10;

const BorderRadius _radius = BorderRadius.all(
  Radius.circular(kAuthButtonRadius),
);

/// The one frame all three buttons are drawn in: fill, optional hairline, the
/// icon slot, the label — and, while [loading], a spinner in their place.
class _AuthButtonFrame extends StatelessWidget {
  const _AuthButtonFrame({
    required this.label,
    required this.labelStyle,
    required this.icon,
    required this.fill,
    required this.onPressed,
    this.outline,
    this.loading = false,
    this.spinnerColor,
  });

  final String label;
  final TextStyle labelStyle;
  final Widget icon;
  final Color fill;
  final BorderSide? outline;
  final VoidCallback? onPressed;
  final bool loading;
  final Color? spinnerColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: _radius,
          side: outline ?? BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: kAuthButtonHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: kAuthButtonPadding,
              ),
              child: Center(
                child: loading
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: spinnerColor,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: kAuthIconSize,
                            child: Center(child: icon),
                          ),
                          const SizedBox(width: kAuthIconGap),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: labelStyle,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Continue with Google" — signs up *or* logs in; the server decides which.
///
/// [onPressed] may return a Future: the button then shows a spinner, and ignores
/// taps, until it completes.
///
/// The label is Google's typeface (Roboto Medium, `#1F1F1F`) at [kAuthLabelSize].
/// [onDark] drops Google's hairline for the tour's blue, where a grey outline
/// around a white button reads as dirt rather than as an edge.
class GoogleAuthButton extends StatefulWidget {
  const GoogleAuthButton({
    super.key,
    required this.onPressed,
    this.onDark = false,
  });

  final dynamic Function() onPressed;
  final bool onDark;

  @override
  State<GoogleAuthButton> createState() => _GoogleAuthButtonState();
}

class _GoogleAuthButtonState extends State<GoogleAuthButton> {
  bool _loading = false;

  Future<void> _handleTap() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthButtonFrame(
    label: 'Continue with Google',
    labelStyle: GoogleFonts.roboto(
      fontSize: kAuthLabelSize,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF1F1F1F),
    ),
    fill: Colors.white,
    outline: widget.onDark ? null : const BorderSide(color: Color(0xFF747775)),
    onPressed: _handleTap,
    loading: _loading,
    spinnerColor: NafiaColors.brand,
    // The package's artwork is a square with the "G" taking about half of it, so
    // it is drawn at twice the slot and cropped to it.
    icon: const OverflowBox(
      maxWidth: kAuthIconSize * 2,
      maxHeight: kAuthIconSize * 2,
      child: Image(
        image: AssetImage(
          'assets/logos/google_light.png',
          package: 'sign_in_button',
        ),
        width: kAuthIconSize * 2,
        height: kAuthIconSize * 2,
      ),
    ),
  );
}

/// "Continue with Apple" — a placeholder until Sign in with Apple is wired up:
/// it says so when tapped.
///
/// [onDark] picks Apple's white style, for the tour's blue; Apple says not to use
/// black on a dark background, so the cream sheet gets black and the tour white.
class AppleAuthButton extends StatelessWidget {
  const AppleAuthButton({super.key, this.onDark = false});

  final bool onDark;

  static const comingSoon = 'Sign in with Apple is coming soon.';

  @override
  Widget build(BuildContext context) {
    final foreground = onDark ? Colors.black : Colors.white;
    return _AuthButtonFrame(
      label: 'Continue with Apple',
      // SF Pro is the platform face on iOS; elsewhere it falls back to the system's.
      labelStyle: TextStyle(
        inherit: false,
        fontFamily: '.SF Pro Text',
        fontSize: kAuthLabelSize,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.32,
        color: foreground,
      ),
      fill: onDark ? Colors.white : Colors.black,
      onPressed: () => showTopToast(context, message: comingSoon),
      icon: SizedBox(
        // The mark's own 25:31 proportions, 17px tall in the 22px slot.
        width: 17 * 25 / 31,
        height: 17,
        child: CustomPaint(painter: AppleLogoPainter(color: foreground)),
      ),
    );
  }
}

/// The provider buttons: Google everywhere, and Apple — first — on iOS only.
/// Sign in with Apple is an iOS convention (and App Store requirement); on
/// Android it is simply not offered.
class ProviderButtons extends StatelessWidget {
  const ProviderButtons({
    super.key,
    required this.onGoogle,
    this.onDark = false,
  });

  /// The Google tap; may return a Future (see [GoogleAuthButton]).
  final dynamic Function() onGoogle;
  final bool onDark;

  /// Whether this platform offers Apple (and so leads with it).
  static bool get showsApple => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final google = GoogleAuthButton(onPressed: onGoogle, onDark: onDark);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showsApple) ...[
          AppleAuthButton(onDark: onDark),
          const SizedBox(height: kAuthButtonGap),
        ],
        google,
      ],
    );
  }
}

/// "Continue with email" — opens the email form. Quieter than the one-tap options
/// (frosted glass on the tour's blue, a soft tan fill on the cream sheet), but the
/// same footprint and just as clearly a choice. Ours, so the face is the app's.
class EmailAuthButton extends StatelessWidget {
  const EmailAuthButton({
    super.key,
    required this.onPressed,
    this.onDark = false,
  });

  final VoidCallback? onPressed;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final foreground = onDark ? Colors.white : NafiaColors.textPrimary;
    return _AuthButtonFrame(
      label: 'Continue with email',
      labelStyle: TextStyle(
        fontSize: kAuthLabelSize,
        fontWeight: FontWeight.w500,
        color: foreground,
      ),
      fill: onDark
          ? Colors.white.withValues(alpha: 0.12)
          : const Color(0xFFEFE8DA),
      outline: onDark
          ? BorderSide(color: Colors.white.withValues(alpha: 0.30))
          : null,
      onPressed: onPressed,
      icon: Icon(
        Icons.mail_outline_rounded,
        size: kAuthIconSize,
        color: foreground,
      ),
    );
  }
}
