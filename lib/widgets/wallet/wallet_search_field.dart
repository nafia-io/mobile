import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../glass_card.dart';
import '../tap_scale_button.dart';

/// The Wallet transactions search box — always shown as a real text field
/// (never collapsed behind an icon button), so it's one less tap to search
/// and one consistent landmark at the top of the list. Same 44px glass-card
/// look the filter/review buttons beside it use.
///
/// The [controller]/[onChanged] wiring is unchanged from the box this
/// replaces (`CollapsibleSearchField`) — this widget only changes the chrome
/// around it (always open, plain clear button instead of open/close).
class WalletSearchField extends StatelessWidget {
  const WalletSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hintText = 'Search transactions...',
    this.semanticLabel = 'Search',
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hintText;
  final String semanticLabel;

  static const height = 44.0;

  void _clear() {
    controller.clear();
    onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: glassSurfaceDecoration(context, radius: height / 2),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(Icons.search_rounded, color: context.nc.textMuted, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              label: semanticLabel,
              textField: true,
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                style: TextStyle(fontSize: 14, color: context.nc.textPrimary),
                decoration: InputDecoration(
                  hintText: hintText,
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: context.nc.textMuted,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  isDense: true,
                ),
              ),
            ),
          ),
          // Only present once there's something to clear — an empty field has
          // nothing for it to do.
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              if (value.text.isEmpty) return const SizedBox(width: 12);
              return TapScaleButton(
                onTap: _clear,
                semanticLabel: 'Clear search',
                child: SizedBox(
                  width: 32,
                  height: height,
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: context.nc.textMuted,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
