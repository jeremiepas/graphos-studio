## 1. Rules and fixtures

- [x] 1.1 `Mnemo.BacklogData`: shapes, decoder, filters, order, blocked text. Verify: `BacklogTest` decoder and filters.
- [x] 1.2 Byte copy of poc-graphos `workflow-backlog.json` under `tests/Mnemo/fixtures/console-backlog/`, embedded in `Fixtures.elm`, listed in the drift check; `start-malformed.json` refreshed. Verify: `.scripts/fixture-drift-check.sh`.
- [x] 1.3 `Mnemo.Backlog`: list state, parameters, outcomes, `actionBlocked`. Verify: `BacklogTest` control tests.

## 2. Page

- [x] 2.1 `Api.getBacklog`, `Api.startFromBacklog`, `Api.queueBody`; `State` wiring (poll, filter, send, open run). Verify: `BacklogTest` body and flow tests.
- [x] 2.2 `Mnemo.BacklogView`, the nav entry with the count, card rules in `Tokens`. Verify: `BacklogTest` page tests.

## 3. Docs and checks

- [x] 3.1 README paragraph; `openspec validate mnemo-backlog --strict`; `elm-test`, `elm-review`, both `elm make`, the three scripts.
- [ ] 3.2 Follow-ups: try the page against a console built from poc-graphos #119 or later (Start and Queue were never sent to a live console while building this change).
