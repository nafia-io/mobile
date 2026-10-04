import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../providers/category_icon_provider.dart';
import '../services/category_icon_cache.dart';
import 'skeleton_text.dart';

/// A subcategory's own icon — the duotone art served by
/// `GET /icons/categories/{id}` and kept by [CategoryIconCache] — drawn in
/// [color].
///
/// This is what a transaction row shows when it has **no merchant logo**: the
/// merchant's own image stays the primary, and this stands in only where that
/// field is empty. The art is `currentColor` throughout, so one file serves
/// every category colour and both themes.
///
/// It never holds a row up. A glyph whose icon is not on the device yet draws a
/// [SkeletonPulse] the size of the icon and swaps it in when the file arrives,
/// so the transaction around it renders at once. And it never leaves a hole:
/// with no [subcategoryId], no icon for it on the server, or no way to reach
/// one, it draws [fallback] — the Material glyph the row used before — so the
/// worst case is the old look, not a blank plate.
class CategoryGlyph extends ConsumerStatefulWidget {
  /// The taxonomy subcategory (`fuel`, `streaming`, …). Null draws [fallback].
  final String? subcategoryId;
  final Color color;
  final double size;
  final IconData fallback;

  const CategoryGlyph({
    super.key,
    required this.subcategoryId,
    required this.color,
    required this.fallback,
    this.size = 22,
  });

  @override
  ConsumerState<CategoryGlyph> createState() => _CategoryGlyphState();
}

class _CategoryGlyphState extends ConsumerState<CategoryGlyph> {
  late final CategoryIconCache _cache;

  String? _svg;
  bool _loading = false;

  /// Which request the answer belongs to — a glyph that is rebuilt for another
  /// row, or reloaded after an invalidation, must ignore the earlier one.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    // Read once: the cache is a process-lifetime store, never swapped under a row.
    _cache = ref.read(categoryIconCacheProvider);
    _cache.generation.addListener(_onSetChanged);
    _resolve();
  }

  @override
  void didUpdateWidget(CategoryGlyph old) {
    super.didUpdateWidget(old);
    if (old.subcategoryId != widget.subcategoryId) _resolve();
  }

  @override
  void dispose() {
    _cache.generation.removeListener(_onSetChanged);
    super.dispose();
  }

  /// The whole set was dropped: what this glyph holds is from the old one.
  void _onSetChanged() => _resolve(notify: true);

  void _resolve({bool notify = false}) {
    final id = widget.subcategoryId;
    final request = ++_request;
    if (id == null) {
      _svg = null;
      _loading = false;
      if (notify) setState(() {});
      return;
    }
    // In memory: draw it this frame, no skeleton.
    final hit = _cache.peek(id);
    if (hit != null) {
      _svg = hit;
      _loading = false;
      if (notify) setState(() {});
      return;
    }
    if (_cache.isUnavailable(id)) {
      _svg = null;
      _loading = false;
      if (notify) setState(() {});
      return;
    }
    _svg = null;
    _loading = true;
    if (notify) setState(() {});
    void settle(String? svg) {
      if (!mounted || request != _request) return;
      setState(() {
        _svg = svg;
        _loading = false;
      });
    }

    // The cache does not throw, but a row must not depend on that: any failure
    // is "no icon", and the fallback draws.
    _cache.load(id).then(settle, onError: (Object _) => settle(null));
  }

  @override
  Widget build(BuildContext context) {
    // A glyph is its own size, whatever it is put in. A plate is a Container with
    // a fixed width and height, which hands its child *tight* constraints, and a
    // SizedBox (which is all an SVG or an Icon is) cannot be smaller than a tight
    // constraint — so without this the art stretched to fill the whole plate and
    // no `size` ever changed it. `Align` loosens them; the factors keep it the
    // glyph's size, not the parent's, where the parent is loose.
    return Align(
      widthFactor: 1,
      heightFactor: 1,
      child: _content(),
    );
  }

  Widget _content() {
    final size = widget.size;
    final svg = _svg;
    if (svg != null) {
      return SvgPicture.string(
        svg,
        width: size,
        height: size,
        theme: SvgTheme(currentColor: widget.color),
        excludeFromSemantics: true,
        // A malformed file must not crash the row; draw what it used to.
        errorBuilder: (_, _, _) =>
            Icon(widget.fallback, color: widget.color, size: size),
      );
    }
    if (_loading) {
      // A rounded square a touch inside the art's own footprint, tinted with the
      // category so the plate reads as "about to hold this category's icon".
      return SizedBox(
        width: size,
        height: size,
        child: Padding(
          padding: EdgeInsets.all(size * 0.1),
          child: SkeletonPulse(
            borderRadius: size * 0.28,
            color: widget.color.withValues(alpha: 0.5),
            minOpacity: 0.25,
            maxOpacity: 0.55,
          ),
        ),
      );
    }
    return Icon(widget.fallback, color: widget.color, size: size);
  }
}
