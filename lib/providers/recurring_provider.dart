import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/recurring_stream.dart';
import '../services/api_service.dart';

final recurringStreamsProvider =
    FutureProvider<RecurringFetch<RecurringStreamsDto>>(
      (ref) => ApiService.fetchRecurringStreams(),
    );
