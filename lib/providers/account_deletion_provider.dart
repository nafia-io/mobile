import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/account_deletion.dart';
import '../services/api_service.dart';

/// The two calls the delete-account screen makes, behind one seam so the
/// screen can be tested without HTTP.
class AccountDeletionApi {
  const AccountDeletionApi();

  Future<DeletionPreview> preview() => ApiService.fetchDeletionPreview();

  Future<void> delete({
    required Set<DeletionReason> reasons,
    String? comment,
  }) => ApiService.deleteAccount(reasons: reasons, comment: comment);
}

final accountDeletionApiProvider = Provider<AccountDeletionApi>(
  (ref) => const AccountDeletionApi(),
);
