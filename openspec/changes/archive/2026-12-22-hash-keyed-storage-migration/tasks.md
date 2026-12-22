## 1. Pure migration logic

- [x] 1.1 Add the lineage record (key, encoder, tolerant decoder with history and time), the declined and claimed keys, and `migrationFor` / `carryEntries` / `candidates` to `Studio.Persist`; verify with `PersistTest` cases (own edit carries, foreign change offers, unknown origin offers unclaimed, superseded/adopted identities stay claimed, an unchanged origin first does not hide another origin's offer, adopting one candidate leaves the others, declined/known identity is left alone, edit log never carried, carry never replaces existing keys)
- [x] 1.2 Add `settle` and `ownEditWrites`; verify with `PersistTest` cases (lineage advance with history, own-edit mark cleared on reloading the same identity, adopt copies without the edit log, adopt onto new state copies nothing, decline remembered per identity, late edit answer writes nothing, an edit during a pending offer does not hide it)

## 2. Studio wiring

- [x] 2.1 Route writes through `storeValue` (updating `model.stored`); report `storage` events and failed writes from `ports.js` on `storageChanged`; persist the carried tuning on a mid-session replacement; verify with `elm make src/Main.elm`
- [x] 2.2 Settle at load only when no offer is pending; settle on Adopt (re-checking `hasState`), Cancel and Escape; settle on the OfferReplay path; carry `{source, base}` on `MutateResult`; apply carried tuning through `applyTuning`; verify with `elm make src/Main.elm` and the `PersistTest` scenarios
- [x] 2.3 Match `Residency.Merged` explicitly in `gotCommunityPage` (no member requests or redraw for a refused page; review of #35); verify with `elm make src/Main.elm`

## 3. Docs and checks

- [x] 3.1 Document the migration in README (stored state section)
- [x] 3.2 Run the `studio:ci` commands (both Elm entries, `elm-test`, `elm-review`, fixture and lint checks) and verify they pass
