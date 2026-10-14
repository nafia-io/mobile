# Currency and time (mobile)

Design notes moved verbatim out of `CLAUDE.md`. Each section is one note, in its original order.

## Scrollable bottom sheets follow `currency_change_sheet.dart`'s shape, spacing included.

**Scrollable bottom sheets follow `currency_change_sheet.dart`'s shape, spacing included.** `SizedBox(16)` → a 40×4 handle → `SizedBox(24)` → a `horizontal: 24` header → `Flexible(ListView(shrinkWrap: true, padding: fromLTRB(24, 20, 24, 0)))` → a pinned `Padding(fromLTRB(24, 20, 24, 24))` footer, all inside `ConstrainedBox(maxHeight: 0.8 * screen)` and a `SafeArea(top: false)`. Internal gaps are multiples of 4 (8/12/16/20). Copying a sheet's _structure_ without its spacing is how the round-up breakdown drifted to a 20px handle gap, an 18px list inset and a trailing `SizedBox(24)` standing in for a bottom padding — none of it wrong on its own, all of it subtly out of step with every other sheet.
