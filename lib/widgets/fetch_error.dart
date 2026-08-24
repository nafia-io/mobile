import 'package:flutter/material.dart';
import '../config/theme.dart';

/// Full-panel "couldn't load" state — icon, headline, subtitle, and an
/// explicit Retry button. The one shared error state for any screen or
/// sheet whose primary content failed to load, so a failure looks and
/// behaves the same way everywhere in the app rather than each screen
/// inventing its own (a swipe-only empty state here, an inline banner over
/// stale data there). Always pairs with a skeleton for the loading state
/// that precedes it — this widget is only for "the fetch already failed."
class FetchErrorState extends StatelessWidget {
  final VoidCallback onRetry;
  final String title;
  final String subtitle;

  const FetchErrorState({
    super.key,
    required this.onRetry,
    this.title = 'Looks like the server went on Umrah.',
    this.subtitle = 'Check your connection and try again, inshaAllah.',
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: context.nc.muted,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.cloud_off_rounded,
              size: 28,
              color: context.nc.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: context.nc.textMuted,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text(
              'Retry',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: OutlinedButton.styleFrom(
              // NafiaTheme's global OutlinedButton default is
              // minimumSize: Size(double.infinity, 52) -- meant for
              // full-width primary/destructive actions like "Delete
              // category". Retry here is a secondary, low-frequency
              // action and should read as a compact button, not a
              // banner stretching edge to edge, so this overrides it
              // back down to a content-sized button.
              minimumSize: const Size(64, 48),
              foregroundColor: NafiaColors.brand,
              side: const BorderSide(color: NafiaColors.brand),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
