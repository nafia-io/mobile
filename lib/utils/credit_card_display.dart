import '../models/bank_connection.dart';

/// Pure decision functions behind the Accounts screen's credit-card rows and
/// detail sheet. Kept out of the widgets (the `utils/transaction_display.dart`
/// precedent) so the thresholds and the calendar arithmetic are unit-tested
/// rather than inferred from a golden.

/// Share of the limit currently drawn, `0..1`.
///
/// Null when there is nothing meaningful to divide by — no limit reported, a
/// zero limit, or no balance. A charge card (no preset limit) is the common
/// real case, and it must render as "no bar", never as 0% or 100%.
double? creditUtilization({required double? balance, required double? limit}) {
  if (balance == null || limit == null || limit <= 0) return null;
  // A statement credit can push the balance negative (the issuer owes *you*) —
  // that's 0% drawn, not a negative bar.
  if (balance <= 0) return 0;
  return (balance / limit).clamp(0.0, 1.0);
}

/// How hard the card is being leaned on. The 30% seam is the one credit
/// scoring models actually use, so it's worth colouring against rather than
/// picking round thirds.
enum CreditUtilizationBand { healthy, moderate, high }

CreditUtilizationBand utilizationBandFor(double utilization) {
  if (utilization < 0.30) return CreditUtilizationBand.healthy;
  if (utilization < 0.70) return CreditUtilizationBand.moderate;
  return CreditUtilizationBand.high;
}

/// Where a card's payment stands right now. [overdue] is the issuer's own flag
/// (Plaid's `is_overdue`) — trusted ahead of the date, since only the issuer
/// knows whether a payment landed.
enum CreditDueStatus { overdue, dueToday, dueSoon, scheduled, unknown }

class CreditDueInfo {
  final CreditDueStatus status;

  /// Whole calendar days from today to the due date; negative once past.
  /// Null when there's no due date to count toward.
  final int? daysUntil;

  /// Ready-to-render copy: "Overdue", "Due today", "Due in 6 days", "Due Oct 12".
  final String? label;

  const CreditDueInfo({required this.status, this.daysUntil, this.label});

  bool get isUrgent =>
      status == CreditDueStatus.overdue ||
      status == CreditDueStatus.dueToday ||
      status == CreditDueStatus.dueSoon;
}

const _kMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Due in N days" is counted in **calendar days**, not 24-hour blocks — a
/// payment due tomorrow morning reads as "Due tomorrow" whether it's now 9am
/// or 11pm tonight. Same rule `relativeTimestampLabel` follows for the
/// notification list.
CreditDueInfo creditDueInfo({
  required DateTime? dueDate,
  required bool? overdue,
  required DateTime now,
}) {
  if (dueDate == null) {
    // The issuer flagged it overdue without giving us a date — still worth
    // saying, since it's the one state the user has to act on.
    if (overdue == true) {
      return const CreditDueInfo(
        status: CreditDueStatus.overdue,
        label: 'Overdue',
      );
    }
    return const CreditDueInfo(status: CreditDueStatus.unknown);
  }

  final today = DateTime(now.year, now.month, now.day);
  final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
  final days = due.difference(today).inDays;

  if (overdue == true || days < 0) {
    return CreditDueInfo(
      status: CreditDueStatus.overdue,
      daysUntil: days,
      label: 'Overdue',
    );
  }
  if (days == 0) {
    return CreditDueInfo(
      status: CreditDueStatus.dueToday,
      daysUntil: 0,
      label: 'Due today',
    );
  }
  if (days == 1) {
    return CreditDueInfo(
      status: CreditDueStatus.dueSoon,
      daysUntil: 1,
      label: 'Due tomorrow',
    );
  }
  if (days <= 7) {
    return CreditDueInfo(
      status: CreditDueStatus.dueSoon,
      daysUntil: days,
      label: 'Due in $days days',
    );
  }
  return CreditDueInfo(
    status: CreditDueStatus.scheduled,
    daysUntil: days,
    label: 'Due ${_kMonths[due.month - 1]} ${due.day}',
  );
}

/// The rate that applies to ordinary spending — the one figure worth showing
/// when there's only room for one. Falls back to whatever single tier exists
/// so a card reporting only `special` still says something.
CreditCardApr? purchaseApr(List<CreditCardApr> aprs) {
  final withRate = aprs.where((a) => a.aprPercentage != null).toList();
  if (withRate.isEmpty) return null;
  for (final a in withRate) {
    if (a.aprType == 'purchase_apr') return a;
  }
  return withRate.first;
}

/// Interest the issuer actually charged across every tier last cycle. Null
/// when no tier reported one — distinct from zero, which is the good case
/// worth stating ("you were charged nothing") rather than hiding.
double? interestChargedTotal(List<CreditCardApr> aprs) {
  final charges = aprs.map((a) => a.interestChargeAmount).whereType<double>();
  if (charges.isEmpty) return null;
  return charges.fold<double>(0, (sum, v) => sum + v);
}

/// Human label for Plaid's APR tier codes. An unrecognised code is title-cased
/// from the wire value rather than dropped — a newer Plaid tier should still
/// render legibly instead of vanishing.
String aprTypeLabel(String aprType) {
  switch (aprType) {
    case 'purchase_apr':
      return 'Purchase APR';
    case 'cash_apr':
      return 'Cash advance APR';
    case 'balance_transfer_apr':
      return 'Balance transfer APR';
    case 'special':
      return 'Promotional APR';
    default:
      if (aprType.isEmpty) return 'APR';
      return aprType
          .replaceAll('_', ' ')
          .split(' ')
          .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
          .join(' ');
  }
}

/// Formats `18.24` as `18.24%`, trimming a trailing `.0` so a flat rate reads
/// as "20%" rather than "20.0%".
String formatAprPercentage(double value) {
  final fixed = value.toStringAsFixed(2);
  final trimmed = fixed.endsWith('.00')
      ? fixed.substring(0, fixed.length - 3)
      : fixed;
  return '$trimmed%';
}
