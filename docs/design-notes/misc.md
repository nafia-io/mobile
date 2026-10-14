# Misc (mobile)

Design notes moved verbatim out of `CLAUDE.md`. Each section is one note, in its original order.

## `NEXT CHARGE` shows the **amount** beside the date (`nextChargeTotalCents` / `nextChargeLabel`), and that is a genuinely different number from the accumulate...

`NEXT CHARGE` shows the **amount** beside the date (`nextChargeTotalCents` / `nextChargeLabel`), and that is a genuinely different number from the accumulated one between the 1st and the 3rd: the headline has already rolled to the new month while last month's closed book is still waiting for the 4th. Naming only one of the two makes the other vanish, which is exactly how $22.64 of August and $7.56 of September came to read as one $30.20 pile. `nextChargeDiffersFromAccrual` gates anything that would otherwise print the same figure twice. **`isBelowMinimum` is judged on the charge, never on what is still accruing** — on the 2nd those are different piles and warning about a shortfall in the one that is not being charged is simply wrong. `fromJson` falls back to the accumulated total when a server doesn't send `nextChargeTotalCents`; before the split they were the same number by definition.

## Condition rows animate in/out.

**Condition rows animate in/out.** `_AnimatedConditionSlot` (keyed by a per-row `UniqueKey`) wraps each `ConditionRow` in `SizeTransition` + `FadeTransition` + a small `SlideTransition` (260ms, the shared `NafiaSwitch` duration); the bottom gap lives inside the transform so it collapses with the row. Removing a row flips `removing` true → the slot reverses its controller, then calls back to splice the list. This is the same motion `AnimatedListSlot` / `AnimatedSliverList` (`widgets/animated_sliver_list.dart`) now package for provider-driven lists (see the Platform & UI list-animation bullet); `_AnimatedConditionSlot` predates the extraction and stays as the in-place variant the editor already manages keys for.
