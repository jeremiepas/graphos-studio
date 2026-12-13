## 1. Pure migration logic

- [x] 1.1 Add the lineage record (key, encoder, decoder) and `migrationFor` / `carryEntries` / candidate summary to `Studio.Persist`; verify with new `PersistTest` cases (own edit carries, foreign change offers, unknown source offers unclaimed, declined/known identity is left alone, edit log never carried)

## 2. Studio wiring

- [x] 2.1 Route per-graph writes through a helper that also updates `model.stored`; persist the carried tuning on a mid-session replacement; verify with `elm make src/Main.elm`
- [x] 2.2 Write the lineage at every load and after a successful connected-mode mutation; run the migration at load (automatic carry with a notice, or the adopt dialog); verify with `elm make src/Main.elm` and the `PersistTest` scenarios

## 3. Docs and checks

- [x] 3.1 Document the migration in README (stored state section)
- [x] 3.2 Run the `studio:ci` commands (both Elm entries, `elm-test`, `elm-review`, fixture and lint checks) and verify they pass
