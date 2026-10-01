import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/theme.dart';
import 'animated_banner.dart';
import 'glass_card.dart';

/// Accent colours for [DismissibleInfoBanner]'s icon badge. Pick the one whose
/// existing app-wide meaning best fits the message — `info`/`gold` read as
/// neutral explainers, `warning` as a caution, `success`/`danger` as a status
/// confirmation. The card itself is always the app's standard surface; only the
/// badge carries the colour.
enum InfoBannerPreset { info, warning, success, danger, gold }

extension _InfoBannerPresetX on InfoBannerPreset {
  Color accent(BuildContext context) => switch (this) {
    InfoBannerPreset.info => NafiaColors.brand,
    InfoBannerPreset.warning => context.nc.warning,
    InfoBannerPreset.success => context.nc.positive,
    InfoBannerPreset.danger => context.nc.negative,
    InfoBannerPreset.gold => NafiaColors.gold,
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
    // The app's card language, not an alert box: the same opaque surface and soft
    // shadow as the goal cards and Home tiles (no tinted fill, no stroked border),
    // with the colour carried by the icon badge alone, and type sized to match the goal
    // cards beside it (14 title, 12 body — the title/subtitle scale of the app's grouped rows, switch rows and Home notification cards).
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassIconBadge(
            icon: icon,
            color: accent,
            size: 36,
            iconSize: 18,
            borderRadius: BorderRadius.circular(12),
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
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  message,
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
