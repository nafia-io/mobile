import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/user_asset.dart';
import '../../providers/asset_types_provider.dart';
import '../../utils/category_color.dart';
import '../pressable_scale.dart';

/// A grid of the asset types a user can declare — returns the picked
/// [AssetType], or null if dismissed. Opened from the "Add an asset" choice
/// in [showAddToWalletSheet] and again from the Assets section's own empty
/// state.
///
/// The catalog itself (which types exist, and which are sellable) comes from
/// the backend — [assetTypesProvider] — fetched only now, the moment this
/// sheet opens, never eagerly. A skeleton grid fills the gap while that
/// request is in flight. The sheet sizes itself to its content (however many
/// rows the catalog needs) up to [_kMaxSheetHeightFraction] of the screen,
/// rather than reserving a fixed fraction of the screen up front — a short
/// catalog doesn't leave a big empty gap below it, and a long one scrolls
/// internally instead of the sheet growing past a sensible max height.
Future<AssetType?> showAssetTypePickerSheet(BuildContext context) {
  return showModalBottomSheet<AssetType>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _AssetTypePickerSheet(),
  );
}

const double _kMaxSheetHeightFraction = 0.85;

class _AssetTypePickerSheet extends ConsumerWidget {
  const _AssetTypePickerSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typesAsync = ref.watch(assetTypesProvider);
    final maxHeight =
        MediaQuery.of(context).size.height * _kMaxSheetHeightFraction;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.nc.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'What kind of asset?',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: context.nc.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                typesAsync.when(
                  data: (types) => types.isEmpty
                      ? _TypesMessage(
                          message: "Couldn't load asset types.",
                          onRetry: () => ref.invalidate(assetTypesProvider),
                        )
                      : _TypeGrid(
                          types: types,
                          onTap: (type) => Navigator.pop(context, type),
                        ),
                  loading: () => const _TypeGridSkeleton(),
                  error: (_, _) => _TypesMessage(
                    message: "Couldn't load asset types.",
                    onRetry: () => ref.invalidate(assetTypesProvider),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Target tile width bounds: below [_kMinTileWidth] labels get cramped, above
/// [_kMaxTileWidth] a short catalog (e.g. 4-5 types) would render as a few
/// oversized blocks. [_columnsFor] picks however many columns of a width in
/// that range fit [availableWidth], then [_TypeGrid] never uses more columns
/// than there are [types] — so a short list lays out as a single, centered
/// row of appropriately-sized tiles instead of a sparse grid with a ragged
/// last row.
const double _kMinTileWidth = 96;
const double _kMaxTileWidth = 132;
const double _kGridSpacing = 12;

int _columnsFor(double availableWidth, int itemCount) {
  final maxCols =
      ((availableWidth + _kGridSpacing) / (_kMinTileWidth + _kGridSpacing))
          .floor()
          .clamp(1, 6);
  final minCols =
      ((availableWidth + _kGridSpacing) / (_kMaxTileWidth + _kGridSpacing))
          .ceil()
          .clamp(1, maxCols);
  if (itemCount <= 0) return maxCols;
  return itemCount.clamp(minCols, maxCols);
}

class _TypeGrid extends StatelessWidget {
  final List<AssetTypeOption> types;
  final ValueChanged<AssetType> onTap;
  const _TypeGrid({required this.types, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _columnsFor(constraints.maxWidth, types.length);
        final tileWidth =
            (constraints.maxWidth - (columns - 1) * _kGridSpacing) / columns;
        return Wrap(
          spacing: _kGridSpacing,
          runSpacing: _kGridSpacing,
          alignment: WrapAlignment.center,
          children: [
            for (final option in types)
              SizedBox(
                width: tileWidth,
                child: _TypeTile(
                  option: option,
                  onTap: () => onTap(option.type),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TypesMessage extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _TypesMessage({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: context.nc.textMuted),
          ),
          const SizedBox(height: 10),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// A pulsing placeholder grid shown while [assetTypesProvider] loads. The
/// real catalog's size isn't known yet, so this fills full rows at whatever
/// column count [_columnsFor] picks for the available width (typically 8-9
/// tiles) — close enough to most real responses that little reflows once
/// data arrives, and it uses the exact same tile width the real grid will.
class _TypeGridSkeleton extends StatelessWidget {
  const _TypeGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _columnsFor(constraints.maxWidth, 0);
        final tileWidth =
            (constraints.maxWidth - (columns - 1) * _kGridSpacing) / columns;
        return Wrap(
          spacing: _kGridSpacing,
          runSpacing: _kGridSpacing,
          children: [
            for (var i = 0; i < columns * 3; i++)
              SizedBox(width: tileWidth, child: const _TypeTileSkeleton()),
          ],
        );
      },
    );
  }
}

class _TypeTileSkeleton extends StatefulWidget {
  const _TypeTileSkeleton();

  @override
  State<_TypeTileSkeleton> createState() => _TypeTileSkeletonState();
}

class _TypeTileSkeletonState extends State<_TypeTileSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, _) => Opacity(
          opacity: _opacity.value,
          child: Container(
            decoration: BoxDecoration(
              color: context.nc.muted,
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 44,
                  height: 10,
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeTile extends StatelessWidget {
  final AssetTypeOption option;
  final VoidCallback onTap;
  const _TypeTile({required this.option, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final icon = option.resolvedIcon;
    final color = option.resolvedColor;
    return PressableScale(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: tintFor(color, isDark: isDark),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(height: 8),
            Text(
              option.shortName,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: context.nc.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
