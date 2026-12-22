## 1. Fixtures and decoders

- [x] 1.1 Copy the eight files of poc-graphos `issue-proposals` (#131) byte for byte into
      `tests/Mnemo/fixtures/console-issue-proposals/`, embed them in `tests/Mnemo/Fixtures.elm`, check them in
      `.scripts/fixture-drift-check.sh` and list them in `.scripts/mnemo-fixture-check.sh`.
- [x] 1.2 Write failing tests for the decoders, the outcomes (200, 409 similar, 409 decided, 4xx and 5xx) and the
      request bodies, then `Mnemo.IssueData` and the four calls of `Mnemo.Api`. Verify: they pass.

## 2. State

- [x] 2.1 Write failing tests for the create flow (similar read, name, create anyway, 409) and the discard rule,
      then `Mnemo.IssueProposals` and the wiring in `Mnemo.State`.

## 3. Views

- [x] 3.1 Write failing view tests (the section, the forms, the link rule, the To approve block), then
      `Mnemo.IssueProposalsView`, `Mnemo.NodeView` and `Mnemo.ApprovalsView`.

## 4. Gates

- [x] 4.1 `elm-test`, `elm-review`, `elm-format --validate`, both `elm make --optimize` targets, `.scripts/*` and
      `openspec validate mnemo-issue-proposals --strict` pass. No create or discard is sent to a live console.
