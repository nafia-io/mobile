import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'nafia_switch.dart';

/// A labeled toggle row on a muted background — title, subtitle, and a
/// `NafiaSwitch` on the trailing edge. The whole row is the tap target, not
/// just the switch: `NafiaSwitch` is wrapped in `IgnorePointer` here so it
/// never independently handles a tap landing on it (which would otherwise
/// double-toggle alongside this row's own `InkWell`) while still rendering
/// fully "enabled" — `onChanged` stays non-null, so it isn't visually dimmed.
class SwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const SwitchRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.nc.muted,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: context.nc.textSecondary),
                    ),
                  ],
                ),
              ),
              IgnorePointer(
                child: NafiaSwitch(value: value, onChanged: onChanged),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
