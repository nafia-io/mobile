import 'package:flutter/material.dart';
import '../config/theme.dart';

/// Toggles the `zakatOnly` filter on [charityOrganizationsProvider] — the
/// masjid picker used by both the manual donation flow
/// (`MasjidSelectionScreen`) and the Round Ups fund picker
/// (`round_up_setup_screen.dart`'s `_FundPickerScreen`). Filtering happens
/// server-side (see `CharityOrganizationRepository.search`'s `zakatOnly`
/// param on the backend), not by hiding rows client-side, so a masjid whose
/// only zakat fund isn't paginated into view yet is still found correctly.
class ZakatFilterChip extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;

  const ZakatFilterChip({super.key, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? NafiaColors.brand : context.nc.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? NafiaColors.brand : context.nc.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              active
                  ? Icons.check_circle_rounded
                  : Icons.volunteer_activism_outlined,
              size: 16,
              color: active ? Colors.white : context.nc.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              'Zakat funds only',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : context.nc.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
