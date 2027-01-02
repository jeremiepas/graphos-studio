## 1. Pin and fixtures

- [x] 1.1 Move the Mnemo pin to poc-graphos `dad4ec2` (console API v6), record its manifest, re-copy the
      fixtures it changed and set `expectedApiVersion` to 6. Verify: `.scripts/fixture-drift-check.sh` passes.
- [x] 1.2 Copy the five files of poc-graphos `library-refactor-proposals` (#141) byte for byte into
      `tests/Mnemo/fixtures/console-library-proposals/`, embed them in `tests/Mnemo/Fixtures.elm` and list them
      in `.scripts/mnemo-fixture-check.sh`.

## 2. Data and state

- [x] 2.1 `Mnemo.LibraryData`: the decoders, the outcomes (200, 409 decided, 502 start failed, other rejections)
      and the request bodies; the calls of `Mnemo.Api`; `libraryProposals` in `Mnemo.ApprovalData`.
- [x] 2.2 `Mnemo.LibraryProposals`: the listing, the approve and refuse forms, and the wiring in `Mnemo.State`
      (read with the Backlog, read the approvals and the Backlog again after a decision, an expired session).

## 3. Views

- [x] 3.1 `Mnemo.LibraryProposalsView`: the Backlog block, the To approve block, the card, the forms and the
      link rule; the candidates table styles in `Studio.DesignSystem.Tokens`.
- [x] 3.2 The abandoned-run block of `Mnemo.GraphView` brought by the pin move.

## 4. Tests and gates

- [x] 4.1 `tests/Mnemo/LibraryProposalsTest.elm`: the decoders against the fixtures, the outcomes, the bodies,
      the flows, the views and both pages; the abandoned block in `tests/Mnemo/RunControlTest.elm`.
- [x] 4.2 `elm-test`, `elm-review`, `elm-format --validate`, both `elm make --optimize` targets, `.scripts/*` and
      `openspec validate mnemo-library-proposals --strict` pass. No approval or refusal is sent to a live
      console.
