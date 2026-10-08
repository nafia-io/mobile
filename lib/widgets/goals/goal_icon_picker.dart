import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../goal_icon.dart';

/// Shows the goal icon grid (Islamic / Everyday) and returns the slug picked,
/// or null when dismissed. [selected] is highlighted.
Future<String?> showGoalIconPicker(BuildContext context, {String? selected}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _GoalIconPickerSheet(selected: selected),
  );
}

class _GoalIconPickerSheet extends StatefulWidget {
  final String? selected;
  const _GoalIconPickerSheet({this.selected});

  @override
  State<_GoalIconPickerSheet> createState() => _GoalIconPickerSheetState();
}

class _GoalIconPickerSheetState extends State<_GoalIconPickerSheet> {
  late bool _islamic = GoalIcon.fromSlug(widget.selected)?.islamic ?? true;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final icons = _islamic ? GoalIcon.islamicIcons : GoalIcon.everydayIcons;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Pick an icon',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: nc.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _Tab(
                  label: 'Islamic',
                  on: _islamic,
                  onTap: () => setState(() => _islamic = true),
                ),
                const SizedBox(width: 8),
                _Tab(
                  label: 'Everyday',
                  on: !_islamic,
                  onTap: () => setState(() => _islamic = false),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final i in icons)
                  _Tile(
                    icon: i,
                    selected: i.slug == widget.selected,
                    onTap: () => Navigator.of(context).pop(i.slug),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _Tab({required this.label, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: on ? nc.brandLight : nc.muted,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: on ? nc.brandAccent : nc.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final GoalIcon icon;
  final bool selected;
  final VoidCallback onTap;
  const _Tile({
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      selected: selected,
      label: icon.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 72,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? nc.brandAccent : nc.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GoalIconBadge(icon: icon, size: 40),
              const SizedBox(height: 5),
              Text(
                icon.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? nc.brandAccent : nc.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
