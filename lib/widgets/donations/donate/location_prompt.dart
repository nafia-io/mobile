import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../../../services/location_service.dart';
import '../../tap_scale_button.dart';

/// Offers location instead of assuming it: why it helps, and the one action that gets it. Asked
/// from here, never on open. For a permission the system will not ask again (or Location Services
/// switched off) the action is Settings. Search works either way, and the copy says so.
class LocationPrompt extends StatelessWidget {
  final LocationPermissionResult status;
  final bool busy;
  final VoidCallback onAllow;
  final VoidCallback onDismiss;

  const LocationPrompt({
    super.key,
    required this.status,
    required this.onAllow,
    required this.onDismiss,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final ask = status == LocationPermissionResult.deniedCanRetry;
    // Allowed, but the phone hasn't given a position: nothing to switch on, only to try again.
    final retry = status == LocationPermissionResult.granted;
    final (title, body, action) = switch (status) {
      LocationPermissionResult.granted => (
        'Couldn’t find your location',
        'It can take a moment to get a fix. Try again, or search by name, city or ZIP.',
        'Try again',
      ),
      LocationPermissionResult.serviceDisabled => (
        'Location Services are off',
        'Switch them on in your phone’s Settings to sort masjids by distance. Search works without it.',
        'Open Settings',
      ),
      LocationPermissionResult.deniedForever => (
        'Location is off for Nafia',
        'Turn it on in Settings to see the masjids nearest you. You can still search above.',
        'Open Settings',
      ),
      _ => (
        'See what’s closest to you',
        'Allow location and we’ll put the nearest masjids first. Searching by name, city or ZIP works either way.',
        'Use my location',
      ),
    };
    final tint = ask ? nc.brandAccent : NafiaColors.gold;
    return Container(
      key: const Key('donate-location-prompt'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(
                  retry
                      ? Icons.location_searching
                      : ask
                      ? Icons.location_on_outlined
                      : Icons.location_off_outlined,
                  size: 20,
                  color: tint,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: nc.textPrimary),
                    ),
                    const SizedBox(height: 3),
                    Text(body, style: TextStyle(fontSize: 12.5, height: 1.4, color: nc.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 52),
            child: Row(
              children: [
                _PillButton(
                  key: const Key('donate-location-allow'),
                  label: action,
                  primary: ask,
                  busy: busy,
                  onTap: onAllow,
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: onDismiss,
                  style: TextButton.styleFrom(
                    foregroundColor: nc.textSecondary,
                    minimumSize: const Size(48, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  child: const Text('Not now'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  final String label;
  final bool primary;
  final bool busy;
  final VoidCallback onTap;
  const _PillButton({super.key, required this.label, required this.primary, required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final fg = primary ? Colors.white : nc.brandAccent;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: busy ? null : onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary ? nc.brandAccent : nc.brandAccent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy) ...[
                SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The quiet line under search results when location is off: the same offer, one line.
class LocationHint extends StatelessWidget {
  final VoidCallback onTap;

  /// Allowed but not found yet: the line offers to try again instead of to turn it on.
  final bool retry;
  const LocationHint({super.key, required this.onTap, this.retry = false});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: retry ? 'Try finding your location again' : 'Turn on location to see the nearest masjids first',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          key: const Key('donate-location-hint'),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: nc.muted.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14)),
          child: Row(
            children: [
              Icon(Icons.location_on_outlined, size: 18, color: nc.brandAccent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  retry
                      ? 'Couldn’t find your location, so these aren’t sorted by distance yet.'
                      : 'Want the nearest ones first? Turn on location and we’ll sort by distance.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: nc.textSecondary),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                retry ? 'Try again' : 'Turn on',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: nc.brandAccent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
