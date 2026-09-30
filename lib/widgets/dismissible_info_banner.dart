import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/theme.dart';
import 'animated_banner.dart';

/// Preset color themes for [DismissibleInfoBanner], each pairing a solid
/// accent (icon/border) with the matching dark-mode-adaptive tinted surface
/// from [NafiaThemeExt]. Pick the one whose existing app-wide meaning best
/// fits the message — `info`/`gold` read as neutral explainers, `warning` as
/// a caution, `success`/`danger` as a status confirmation.
enum InfoBannerPreset { info, warning, success, danger, gold }

extension _InfoBannerPresetX on InfoBannerPreset {
  Color accent(BuildContext context) => switch (this) {
    InfoBannerPreset.info => NafiaColors.brand,
    InfoBannerPreset.warning => context.nc.warning,
    InfoBannerPreset.success => context.nc.positive,
    InfoBannerPreset.danger => context.nc.negative,
    InfoBannerPreset.gold => NafiaColors.gold,
  };

  Color surface(BuildContext context) => switch (this) {
    InfoBannerPreset.info => context.nc.brandLight,
    InfoBannerPreset.warning => context.nc.warningSurface,
    InfoBannerPreset.success => context.nc.positiveSurface,
    InfoBannerPreset.danger => context.nc.negativeSurface,
    InfoBannerPreset.gold => context.nc.goldLight,
  };
}

/// The app's standard dismiss-forever explainer banner.
///
/// Give every call site a distinct, stable [storageKey] — it's namespaced
/// into a SharedPreferences flag (`dismissed_banner_<storageKey>`) that,
/// once the user taps the X, hides that banner permanently on this device.
/// This replaces writing a bespoke `FooBannerService` (the pattern behind
/// e.g. `AmanaAboutCardService`/`SadaqahBannerService`) for every new banner
/// — new dismiss-forever banners should reach for this widget directly.
///
/// Wrapped in [AnimatedBanner] for the app's shared fade/slide/collapse
/// motion, so dismissal animates out instead of vanishing outright. Always
/// mount this unconditionally in the tree (never behind an `if`, per
/// [AnimatedBanner]'s own contract) — the widget renders nothing itself
/// once dismissed, or before the persisted flag has finished loading.
class DismissibleInfoBanner extends StatefulWidget {
  const DismissibleInfoBanner({
    super.key,
    required this.storageKey,
    required this.message,
    this.title,
    this.icon = Icons.info_outline_rounded,
    this.preset = InfoBannerPreset.info,
    this.margin = const EdgeInsets.fromLTRB(20, 0, 20, 12),
  });

  /// Namespaced into the persisted dismissal flag — must be stable and
  /// unique per banner (e.g. `'goals_virtual_explainer'`).
  final String storageKey;

  final String? title;
  final String message;
  final IconData icon;
  final InfoBannerPreset preset;
  final EdgeInsetsGeometry margin;

  @override
  State<DismissibleInfoBanner> createState() => _DismissibleInfoBannerState();
}

class _DismissibleInfoBannerState extends State<DismissibleInfoBanner> {
  bool _checked = false;
  bool _dismissed = false;

  String get _prefsKey => 'dismissed_banner_${widget.storageKey}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _dismissed = prefs.getBool(_prefsKey) ?? false;
      _checked = true;
    });
  }

  Future<void> _dismiss() async {
    setState(() => _dismissed = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, true);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _checked && !_dismissed;
    return AnimatedBanner(
      visible: visible,
      margin: widget.margin,
      child: visible
          ? _InfoBannerCard(
              title: widget.title,
              message: widget.message,
              icon: widget.icon,
              preset: widget.preset,
              onDismiss: _dismiss,
            )
          : null,
    );
  }
}

class _InfoBannerCard extends StatelessWidget {
  const _InfoBannerCard({
    required this.message,
    required this.icon,
    required this.preset,
    required this.onDismiss,
    this.title,
  });

  final String? title;
  final String message;
  final IconData icon;
  final InfoBannerPreset preset;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final accent = preset.accent(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: preset.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  message,
                  // textSecondary, not textMuted — the tinted `surface()`
                  // backgrounds this sits on (especially `info`'s brandLight,
                  // a near-white pale blue in light mode) are light enough
                  // that textMuted's contrast against them reads as barely
                  // legible; textSecondary is still visually de-emphasized
                  // relative to the title but stays comfortably readable.
                  style: TextStyle(
                    fontSize: 12,
                    color: context.nc.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 32,
            height: 32,
            child: IconButton(
              icon: Icon(
                Icons.close_rounded,
                size: 16,
                color: context.nc.textMuted,
              ),
              padding: EdgeInsets.zero,
              onPressed: onDismiss,
            ),
          ),
        ],
      ),
    );
  }
}
