import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The blue night behind the onboarding tour and sign-in: a deep vertical brand
/// gradient under the "Barakah Horizon" art (`assets/illustrations/backgrounds/`).
///
/// With [scene] (sign-in) the whole picture shows — crescent, stars and, above
/// the sheet, the dunes with their gold rim line. It is anchored to the bottom,
/// because the sheet is: the horizon then always lands just above it, whatever
/// the phone's height. Without it (the tour, paywall and account setup, whose
/// copy sits directly on the backdrop) only the sky is drawn, dissolving before
/// it reaches the copy, so the art never sits under text.
class OnboardingBackdrop extends StatelessWidget {
  const OnboardingBackdrop({
    super.key,
    required this.child,
    this.scene = false,
    this.night = false,
  });

  final Widget child;
  final bool scene;

  /// The deep night sky whatever the theme — for a page whose small copy must
  /// read at a glance (the delete-account flow). The bright brand blue holds
  /// white headlines but not 72%-white body text: that measured 3.5–4.3:1, under
  /// the 4.5:1 small text needs; on the night it is 9–11:1.
  final bool night;

  static const LinearGradient _light = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0, 0.55, 1],
    colors: [Color(0xFF2357DE), Color(0xFF1D4ED8), Color(0xFF18307A)],
  );

  static const LinearGradient _dark = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0, 0.55, 1],
    colors: [Color(0xFF15275A), Color(0xFF0F1A33), Color(0xFF0A1128)],
  );

  @override
  Widget build(BuildContext context) {
    final isDark = night || Theme.of(context).brightness == Brightness.dark;
    final asset =
        'assets/illustrations/backgrounds/'
        'login_${isDark ? 'dark' : 'light'}.svg';
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(gradient: isDark ? _dark : _light),
        ),
        if (scene)
          Positioned.fill(
            child: RepaintBoundary(
              child: SvgPicture.asset(
                asset,
                fit: BoxFit.cover,
                alignment: Alignment.bottomCenter,
              ),
            ),
          )
        else
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 420,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.4, 1],
                colors: [Colors.white, Colors.white, Colors.transparent],
              ).createShader(rect),
              child: RepaintBoundary(
                child: SvgPicture.asset(
                  asset,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}
