## 1. Rules and fixtures

- [x] 1.1 `Mnemo.ApprovalData`: shapes, decoder, `requestsFor` (form, JSON, `select_space`, path guard). Verify: `ApprovalsTest` decoder and requests.
- [x] 1.2 `Mnemo.Approvals`: list state, controls, `409` and other refusals, digest. Verify: `ApprovalsTest` control tests.
- [x] 1.3 Byte copy of poc-graphos `approvals.json` under `tests/Mnemo/fixtures/console-approvals/`, embedded in `Fixtures.elm`, listed in the drift check. Verify: `.scripts/fixture-drift-check.sh`.

## 2. Page

- [x] 2.1 `Api.getApprovals`, `Api.sendApproval`; `State` wiring (poll, select space, approve, restore). Verify: `ApprovalsTest` flow tests.
- [x] 2.2 `Mnemo.ApprovalsView`, the nav entry with the count, card rules in `Tokens`. Verify: `ApprovalsTest` page tests.

## 3. Docs and checks

- [x] 3.1 README paragraph; `openspec validate mnemo-to-approve --strict`; `elm-test`, `elm-review`, both `elm make`, the three scripts.
- [ ] 3.2 Follow-ups: a refuse route and a generated summary in poc-graphos; try the page against a console built from poc-graphos #116 or later.
