# Tasks

Each group writes its checks before its code. Every build and test runs through `devenv shell`.
No test reaches a console: the answers come from the fixtures. Decision numbers refer to
`design.md`; requirement and scenario names are those of the two specs. Each group ends with
`devenv tasks run studio:ci` green. Measurements go, with the date and the command, in
`verification.md` of this change. The graph Studio is not changed.

## 1. The contract and the baseline

- [x] 1.1 A person's step, read-only: in the `solario` space, the number of delivery workflows, how
  many wait for a person, and for the deliveries whose `w3` was given, the time between reaching
  `wt` and the approval (from the delivery events). Record the figures and the commands as the
  baseline of the hypothesis.
- [x] 1.2 Record in `verification.md` whether `console-delivery` is merged in `poc-graphos`, what
  the pinned Mnemo of the dev stack serves under `/api/deliveries`, and whether its fixtures exist
  in `mnemo/test/fixtures/console-api/`.
- [x] 1.3 Write the five fixtures of decision 6 (copied when emitted, otherwise written from the
  `console-delivery` spec into `tests/Mnemo/fixtures/provisional/`): a list with a delivery at a
  human `s10`, one at `wt` with `w3` pending, one done and one never synced; a board at `s10` with
  `w3` given; the approval's `200` board and its `409` and `404` refusals. Verify: `studio:ci`
  lists the provisional files.

## 2. The decoders and the reads

- [x] 2.1 Checks first: one decoder test per fixture of 1.3, and a test that a renamed field fails
  the decoder (scenario *A changed shape*). Record whether a new Elm dependency is needed
  (expected: none). Verify: the tests fail.
- [x] 2.2 Add the types and decoders of a delivery line, a board, an approval and an event to
  `src/Mnemo/Decode.elm`, and the two reads and the approval write to `src/Mnemo/Api.elm`; make
  2.1 pass.

## 3. The list

- [x] 3.1 Checks first, on pure functions: the rule that a delivery waits for a person (decision 2:
  human step, pending approval at its gated step, neither), the row order, the filter counts, "not
  synced" and "done" texts, and who does the step ("a person" or the model). Verify: they fail.
- [x] 3.2 Add `src/Mnemo/Deliveries.elm` with the list view, the Runs / Deliveries switch in the
  list column (decision 1), the header count, and the reads on selection, space change and poll
  only while shown (decision 3); make 3.1 pass and the scenarios of *The page switches between Runs
  and Deliveries* pass in `tests/Mnemo/AppTest.elm`.

## 4. The board and the approval

- [x] 4.1 Checks first: the scenarios of *The board of one delivery shows every step and its
  approvals* (human merge with the backfill command and no control, approval given, delivery gone)
  and of *A person gives a pending approval from the board* (approve, `409`, no name, not reached),
  including that the control is disabled while sending and that no board change happens before
  `200` (decision 5). Verify: they fail.
- [x] 4.2 Add the board to the detail column, the Approve control with the page's name field, and
  the write with the session's `X-CSRF-Token`; make 4.1 pass.
- [x] 4.3 Checks first, then code: the scenarios of *The view stays usable when a delivery route
  fails* (not served, a poll fails, `401`) and *A delivery approval is refused* of
  `mnemo-workbench`.

## 5. Contract, design system and live check

- [ ] 5.1 When `console-delivery` is merged: replace the provisional fixtures with copies of the
  emitted ones, and fix any decoder the copies break. Verify: `studio:ci` lists no provisional
  delivery fixture.
- [x] 5.2 Keyboard and design system: switch, rows, filter, steps and Approve reachable and
  operable by keyboard with a visible focus and a label; no colour literal outside the tokens
  (token lint); `elm-review` green. Document the view and its one write in `README.md`.
- [ ] 5.3 Needs a person and the real console: with `mnemo web --frontend-dir public/mnemo` on the
  `solario` space, compare the Deliveries list with `mnemo delivery status --json` (same issues,
  steps, counts, waiting rule) and the board of one delivery with `mnemo delivery status <issue>`;
  record the time of one `/api/deliveries` read. Give no approval for this check.
- [x] 5.4 Run `openspec validate mnemo-deliveries --strict` and record the output in
  `verification.md`.
