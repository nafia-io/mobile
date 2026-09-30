import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/net_worth_history.dart';
import '../services/api_service.dart';

/// Fetches the net-worth chart series for one range — the redesigned Accounts
/// screen's chart. Keyed by [NetWorthRange] so switching the range pill
/// re-fetches only when that range hasn't been loaded yet (Riverpod caches
/// each family member independently).
final netWorthHistoryProvider =
    FutureProvider.family<NetWorthHistory, NetWorthRange>(
      (ref, range) => ApiService.fetchNetWorthHistory(range),
    );
