import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/zakat_overview.dart';

/// The figures the Zakat tab shows. Placeholder data until the backend has
/// hawl and nisab logic — swap the body for a notifier that fetches, and the
/// tab follows.
final zakatOverviewProvider = Provider<ZakatOverview>(
  (ref) => ZakatOverview.sample,
);
