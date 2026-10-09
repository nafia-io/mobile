import 'package:flutter/material.dart';

import '../config/theme.dart';

/// The pinned footer of a one-question-per-screen flow (Create goal, Donate): the primary button
/// and one quiet line under it.
///
/// The button keeps its size and place whatever it says. A change of label or helper line is a
/// short cross-fade, never a swap, and the helper's line is always reserved so the button does not
/// shift when it arrives. While [checking] the button is held, says so, and shows a spinner.
class WizardBottomBar extends StatelessWidget {
  final String label;
  final String helper;
  final bool enabled;
  final bool loading;
  final bool checking;
  final VoidCallback onPressed;
  final Key? buttonKey;

  const WizardBottomBar({
    super.key,
    required this.label,
    required this.helper,
    required this.enabled,
    required this.loading,
    required this.onPressed,
    this.checking = false,
    this.buttonKey,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    Widget fade(Widget child, Object key) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
      child: KeyedSubtree(key: ValueKey(key), child: child),
    );
    final Widget content = loading
        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
        : fade(
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (checking) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            '$label|$checking',
          );
    return Container(
      padding: EdgeInsets.fromLTRB(24, 12, 24, 12 + MediaQuery.paddingOf(context).bottom * 0.5),
      decoration: BoxDecoration(
        color: nc.scaffold,
        border: Border(top: BorderSide(color: nc.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              key: buttonKey,
              onPressed: enabled ? onPressed : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: NafiaColors.brand,
                foregroundColor: Colors.white,
                disabledBackgroundColor: checking || loading
                    ? NafiaColors.brand.withValues(alpha: 0.6)
                    : NafiaColors.brand.withValues(alpha: 0.35),
                disabledForegroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: content,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 16,
            child: fade(
              Text(
                helper,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: nc.textMuted),
              ),
              helper,
            ),
          ),
        ],
      ),
    );
  }
}
