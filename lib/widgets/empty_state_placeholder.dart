import 'package:flutter/material.dart';
import '../config/theme.dart';

/// The app's standard "nothing here yet" placeholder — an icon in a muted
/// circle, a title, and an optional subtitle, centered. This is for a
/// screen or section that has genuinely no data; a load that *failed* uses
/// [FetchErrorState] instead, which is the same shape plus a Retry button.
class EmptyStatePlaceholder extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  const EmptyStatePlaceholder({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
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
            child: Icon(icon, size: 28, color: context.nc.textMuted),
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
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.nc.textMuted,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
