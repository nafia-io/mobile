import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/net_worth_breakdown.dart';
import '../services/api_service.dart';

/// Home's tappable net worth hero — `GET /finances/net-worth/breakdown`. A
/// plain (family-free) `FutureProvider`, mirroring [netWorthHistoryProvider]:
/// the sheet fetches on open and there's exactly one of it, unlike the
/// history chart's per-range family.
final netWorthBreakdownProvider = FutureProvider<NetWorthBreakdown>(
  (ref) => ApiService.fetchNetWorthBreakdown(),
);
