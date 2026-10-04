import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../islamic_header_background.dart';
import 'header_back_button.dart';

/// The brand header banner for a pushed page that has no tabs (Budgets, Goals):
/// the same banner, back button and Fraunces title [PageTabHeader] draws for
/// Recurring, minus the tab bar. Fixed height — it doesn't collapse, since
/// there is nothing in it to make room for.
///
/// The back button and title share one `Row` centre line, so they can't drift
/// apart the way two independently positioned widgets can.
class BackTitleHeader extends StatelessWidget {
  const BackTitleHeader({
    super.key,
    required this.title,
    this.onBack,
    this.actions = const [],
  });

  final String title;

  /// Defaults to popping, or going Home when there's nothing underneath (a
  /// notification tap or deep link) — see [popOrGoHome].
  final VoidCallback? onBack;

  /// Trailing [HeaderActionButton]s.
  final List<Widget> actions;

  /// Content height below the status bar — [PageTabHeader.collapsedContentHeight].
  static const double contentHeight = 58;

  /// The space between the banner and the first thing in the body (a search
  /// field, a card, the first row). Every screen under this header starts its
  /// body with this much — it matches Sadaqah's — so the gap can't drift
  /// screen to screen the way 0 / 4 / 8 / 12 / 20 had.
  static const double bodyGap = 16;

  /// The banner is always brand blue/navy, so the status bar's icons must be
  /// light whatever the app theme (the bottom-nav shell sets the same).
  static const SystemUiOverlayStyle overlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );

  static final TextStyle _titleStyle = GoogleFonts.fraunces(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: IslamicHeaderBackground(
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: contentHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  HeaderBackButton(onTap: onBack ?? () => popOrGoHome(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _titleStyle,
                    ),
                  ),
                  for (final a in actions) ...[const SizedBox(width: 8), a],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
