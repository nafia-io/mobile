/// Provider-agnostic account bucket — mirrors the backend's
/// `io.nafia.domain.AccountClass`. Drives the Accounts screen's Cash / Credit
/// cards / Investments / Loans sections and whether a balance counts as an
/// asset or a liability.
enum AccountClass {
  cash,
  credit,
  investment,
  loan,
  other;

  bool get isLiability =>
      this == AccountClass.credit || this == AccountClass.loan;

  /// Any wire value this build doesn't recognize falls back to [other] rather
  /// than throwing — a newer server's class must not crash the Accounts screen.
  static AccountClass fromWire(String? raw) {
    switch (raw) {
      case 'CASH':
        return AccountClass.cash;
      case 'CREDIT':
        return AccountClass.credit;
      case 'INVESTMENT':
        return AccountClass.investment;
      case 'LOAN':
        return AccountClass.loan;
      default:
        return AccountClass.other;
    }
  }
}
