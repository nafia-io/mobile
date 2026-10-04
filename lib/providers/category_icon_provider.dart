import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/category_icon_cache.dart';

/// The one on-device store of category icons (see [CategoryIconCache]). A
/// provider so a test can hand a widget a cache that touches neither disk nor
/// network; the app itself always gets the shared instance.
final categoryIconCacheProvider = Provider<CategoryIconCache>(
  (ref) => CategoryIconCache.instance,
);
