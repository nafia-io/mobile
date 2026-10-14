import 'package:flutter/material.dart';

import '../../utils/currencies.dart';
import '../../utils/currency_format.dart';
import '../amount_input.dart';
import '../contribution_sheet.dart';
import '../currency_picker_sheet.dart';
import '../date_picker_field.dart';
import '../../utils/calendar_date.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/amanah.dart';
import '../../models/sadaqah_feed_item.dart';
import '../../services/receipt_file_service.dart';
import '../donations/donate/donate_parts.dart' show MasjidLogo;
import '../tax_receipts/country_flag.dart';
import '../../providers/amanah_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/goals_provider.dart';
import '../../providers/sadaqah_provider.dart';
import '../action_sheet_menu.dart';
import '../animated_sliver_list.dart';
import '../app_empty_state.dart';
import '../confirmation_sheet.dart';
import '../dismissible_info_banner.dart';
import '../insights/month_picker.dart';
import '../reports/month_pill.dart';
import '../skeleton_text.dart';
import '../fetch_error.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import '../navigation/swipeable_tab_view.dart';
import '../transaction_detail_sheet.dart';
import '../transaction_skeletons.dart';
import '../wallet_transaction_card.dart';

import '../glass_card.dart';
import '../goal_icon.dart';
import '../info_sheet.dart';
import '../nafia_switch.dart';
import '../top_toast.dart';
import '../../models/zakat_overview.dart';
import '../../providers/zakat_provider.dart';

part 'deen_widgets/amana_tab.dart';
part 'deen_widgets/overview_card.dart';
part 'deen_widgets/progress_track.dart';
part 'deen_widgets/record_sheet.dart';
part 'deen_widgets/summary_sub_tab.dart';
part 'deen_widgets/donation_detail_sheet.dart';
part 'deen_widgets/zakat_tab.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Sub-tab enum (still public for deen_screen.dart)
// ─────────────────────────────────────────────────────────────────────────────

// A charitable commitment is modelled as a Goal, so there is no Pledges tab.
// [AmanahType] still carries PLEDGE so a legacy row the API returns keeps
// parsing; it has no tab and never renders.
enum AmanaSubTab { debtsOwed, loansGiven }
