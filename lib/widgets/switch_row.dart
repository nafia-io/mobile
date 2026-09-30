import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'nafia_switch.dart';

/// A labeled toggle row on a muted background — title, subtitle, and a
/// `NafiaSwitch` on the trailing edge. The whole row is the tap target, not
/// just the switch: `NafiaSwitch` is wrapped in `IgnorePointer` here so it
/// never independently handles a tap landing on it (which would otherwise
/// double-toggle alongside this row's own `InkWell`).
///
/// [enabled] (default `true`) is for a row that's genuinely non-interactive
/// right now — e.g. a topic switch while the master switch is off, or the
/// master switch itself while the OS permission is denied. It disables the
/// row's own tap target *and* passes `onChanged: null` through to
/// `NafiaSwitch` so it renders visually dimmed, rather than looking fully
/// interactive while silently doing nothing. Passing a no-op `onChanged`
/// with `enabled: true` (or omitted) still renders as interactive — callers
/// that only need the switch inert, not visibly disabled, keep doing that.
class SwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  const SwitchRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.nc.muted,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? () => onChanged(!value) : null,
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
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IgnorePointer(
                child: NafiaSwitch(
                  value: value,
                  onChanged: enabled ? onChanged : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
