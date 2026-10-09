import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/link_quota.dart';

/// "3 of 5 bank connections used" over a segmented bar: connected banks solid,
/// ones disconnected this month (still counted) amber, free slots empty.
class LinkQuotaMeter extends StatelessWidget {
  final LinkQuota quota;
  const LinkQuotaMeter({super.key, required this.quota});

  @override
  Widget build(BuildContext context) {
    final free = (quota.limit - quota.used).clamp(0, quota.limit);
    final pendingNote = quota.pendingNote;
    return Semantics(
      container: true,
      label: '${quota.usageLabel} bank connections used',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Bank connections',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textSecondary,
                    ),
                  ),
                ),
                Text(
                  quota.usageLabel,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Row(
                  children: [
                    if (quota.active > 0)
                      Expanded(
                        flex: quota.active,
                        child: const ColoredBox(color: NafiaColors.brand),
                      ),
                    if (quota.pendingRelease > 0)
                      Expanded(
                        flex: quota.pendingRelease,
                        child: const ColoredBox(color: NafiaColors.warning),
                      ),
                    if (free > 0)
                      Expanded(
                        flex: free,
                        child: ColoredBox(color: context.nc.border),
                      ),
                  ],
                ),
              ),
            ),
            if (pendingNote != null) ...[
              const SizedBox(height: 10),
              Text(
                pendingNote,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: context.nc.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
