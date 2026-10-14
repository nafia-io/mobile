import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../utils/currency_format.dart';
import '../config/theme.dart';
import 'animated_sliver_list.dart' show kListItemMotion;
import '../models/account.dart';
import '../models/category.dart';
import '../models/goal.dart';
import '../models/tag.dart';
import '../providers/tags_provider.dart';
import '../providers/transaction_edits.dart';
import 'tags/tag_chip.dart';
import 'tags/tag_picker_sheet.dart';
import '../models/transaction.dart';
import '../providers/accounts_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/data_refresh.dart';
import '../providers/goal_history_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/review_provider.dart';
import '../providers/sadaqah_provider.dart';
import '../providers/transactions_provider.dart';
import '../router/app_router.dart' show goRouter;
import '../services/api_service.dart';
import '../services/root_container.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../utils/transaction_display.dart';
import 'categories/category_picker_sheet.dart';
import 'categories/subcategory_choice_sheet.dart';
import 'category_glyph.dart';
import 'copyable_line.dart';
import 'goal_icon.dart';
import 'top_toast.dart';
import 'transaction_kind_sheet.dart';
import 'transaction_list_item.dart';

part 'transaction_detail_sheet/sheet.dart';
part 'transaction_detail_sheet/content.dart';
part 'transaction_detail_sheet/row_card.dart';
part 'transaction_detail_sheet/category_and_subcategory.dart';
part 'transaction_detail_sheet/goal_link.dart';
part 'transaction_detail_sheet/note.dart';
part 'transaction_detail_sheet/kind.dart';
part 'transaction_detail_sheet/seen.dart';

/// Opens a bottom sheet with full transaction details.
///
/// [seed] — the row the caller just tapped — is not a placeholder to be
/// discarded once "real" data arrives; it **is** real data, fetched at most a
/// page-load ago, and by this point in the app it already carries everything
/// the sheet renders (merchant, amount, category, tags, sadaqah, goal link,
/// note — see mobile/CLAUDE.md's "The transaction list carries tag ids" and
/// the currency-conversion work alongside it). So the sheet shows it
/// immediately, full detail, on the very first frame — no skeleton, because
/// there is nothing here actually unknown. See [_TransactionDetailSheetState]
/// for the one thing that *is* fetched in the background.
/// An edit made inside the sheet is published on the shared channel (see
/// `providers/transaction_edits.dart`), not handed to a callback: the review
/// deck, the Wallet list and this sheet's own copy all hear it from there, so
/// a caller holding the same transaction elsewhere needs nothing wired.
///
/// [markSeenOnOpen] defaults to true — opening a transaction from the Wallet
/// list is seeing it (see [_TransactionDetailSheetState._markSeenOnOpen]).
/// The review deck passes false: a card it merely opens for a closer look
/// has not been swiped, dismissed, or bulk-acknowledged yet, and none of
/// those happened just because the sheet was opened over it.
Future<void> showTransactionDetail(
  BuildContext context,
  Transaction seed, {
  bool markSeenOnOpen = true,
}) {
  // Let go of whatever field holds focus (the Wallet search box, typically)
  // *before* the route is pushed. Flutter restores a popped route's previously
  // focused node, so a field left focused here would be handed focus back the
  // moment the sheet closes and Android would raise the keyboard over a screen
  // the user only wanted to return to.
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    isScrollControlled: true,
    // Bounds the sheet by the top safe area (status bar / notch): without it a
    // scroll-controlled sheet may extend under them. Together with the scroll
    // view inside, a sheet taller than the screen scrolls instead of clipping.
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) =>
        _TransactionDetailSheet(seed: seed, markSeenOnOpen: markSeenOnOpen),
  );
}
