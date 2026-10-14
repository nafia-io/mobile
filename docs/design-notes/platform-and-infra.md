# Platform and infra (mobile)

Design notes moved verbatim out of `CLAUDE.md`. Each section is one note, in its original order.

## The icon set rides the existing config-version mechanism

**The icon set rides the existing config-version mechanism** — `revisions.icons` on `/auth/me` and every sign-in, next to `categories`, reconciled in `AuthNotifier._checkSession` by `ConfigSyncService.reconcile`. That gained `invalidators` for exactly this shape: a namespace whose data is read sparsely and per use does not get *fetched* when its version moves, it gets *dropped* (`ConfigInvalidator`), and the new version is recorded; the data is then fetched again on demand under it. **Use `invalidators` for the next namespace like this** (rarely-changing, read-per-use), `fetchers` for what every screen needs at launch. A changed version calls `CategoryIconCache.invalidate`, which deletes every file, clears memory, and bumps `generation` — a `ValueNotifier` every `CategoryGlyph` listens to, so rows already on screen reload too, not only the ones scrolled in afterwards. The icons namespace is **not** in `_configNamespaces`, so a sign-out keeps it: the set is the same for everyone and holds nothing of the user's.
