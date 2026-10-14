import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/tax_receipt.dart';
import '../services/api_service.dart';

/// The one outside reach of the tax receipts list, so tests can stand in for it.
class TaxReceiptsApi {
  const TaxReceiptsApi();
  Future<TaxReceiptsPage> fetch({int? year}) => ReceiptsApi.fetchTaxReceipts(year: year);
}

final taxReceiptsApiProvider = Provider<TaxReceiptsApi>((_) => const TaxReceiptsApi());

class TaxReceiptsState {
  final TaxReceiptsPage? page;
  final bool isLoading;
  final String? error;

  /// The year being looked at; null = "the latest year that has receipts".
  final int? year;

  const TaxReceiptsState({this.page, this.isLoading = false, this.error, this.year});

  TaxReceiptsState copyWith({Object? page = _keep, bool? isLoading, Object? error = _keep, Object? year = _keep}) =>
      TaxReceiptsState(
        page: identical(page, _keep) ? this.page : page as TaxReceiptsPage?,
        isLoading: isLoading ?? this.isLoading,
        error: identical(error, _keep) ? this.error : error as String?,
        year: identical(year, _keep) ? this.year : year as int?,
      );

  static const Object _keep = Object();
}

/// The caller's tax receipts for one year. Demand-driven: the screen asks when it opens.
///
/// Nothing is cached across opens on purpose. A receipt is issued by the server some seconds after
/// a gift, so a list held from earlier would be missing exactly the one a donor came to fetch.
class TaxReceiptsNotifier extends Notifier<TaxReceiptsState> {
  int _request = 0;

  @override
  TaxReceiptsState build() => const TaxReceiptsState();

  /// Loads [year] (or the latest). A load over existing content keeps showing it until the answer
  /// lands — a skeleton is for the first load only.
  Future<void> fetch({int? year}) async {
    final id = ++_request;
    state = state.copyWith(isLoading: true, error: null, year: year ?? state.year);
    try {
      final page = await ref.read(taxReceiptsApiProvider).fetch(year: year ?? state.year);
      if (id != _request) return;
      state = TaxReceiptsState(page: page, year: page.year);
    } catch (e) {
      if (id != _request) return;
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> selectYear(int year) => fetch(year: year);

  void reset() {
    _request++;
    state = const TaxReceiptsState();
  }
}

final taxReceiptsProvider = NotifierProvider<TaxReceiptsNotifier, TaxReceiptsState>(TaxReceiptsNotifier.new);
