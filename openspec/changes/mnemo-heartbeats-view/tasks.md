# Tasks

Each group writes its checks before its code. Every build and test runs through `devenv shell`.
No test reaches a console: the answers come from the fixtures. Decision numbers refer to
`design.md`; requirement and scenario names are those of the two specs. Each group ends with
`devenv tasks run studio:ci` green. Measurements go, with the date and the command, in
`verification.md` of this change. The graph Studio is not changed.

## 1. The contract and the baseline

- [ ] 1.1 Record in `verification.md` what the pinned Mnemo of the dev stack serves under `/api` and
  whether `mnemo/test/fixtures/console-api/` exists in `poc-graphos` at that pin, and whether
  `console-orchestrators` is applied.
- [ ] 1.2 Write the fixtures of the contract into `tests/Mnemo/fixtures/provisional/` (or copy the
  emitted files into `tests/Mnemo/fixtures/` when they exist): the `GET /api/orchestrators` answer
  with one live and one dead orchestrator on two spaces, each with its last heartbeat, its sequence,
  its held/launched/left-to-a-person, its causes, its restarts, its last exit and the path of its log;
  the answer of start, stop and beat for `200`, and of `401`, `403`, `409`, `422`. Add a step to
  `studio:ci` that prints the name of every file under `provisional/` (it does not fail the build);
  check first that it prints nothing on `main` and the new files on this branch.
- [ ] 1.3 A person's step, read-only on the memory graph of the `graphos-studio` space: the number of
  spaces the console serves, and how many of their orchestrators are live. Record the figures and the
  query, as the baseline of the hypothesis.

## 2. The decoders

- [ ] 2.1 Checks first: one decoder test per fixture of 1.2, and a test that a renamed field fails the
  decoder (scenario *A changed shape*). Record whether a new Elm dependency is needed (expected:
  none).
- [ ] 2.2 Add the types and decoders of an orchestrator card and a held run to `src/Mnemo/Decode.elm`,
  and the reads of `GET /api/orchestrators` and the answer of each write to `src/Mnemo/Api.elm`; make
  2.1 pass.

## 3. The view lists every configured orchestrator

- [ ] 3.1 Checks first, on pure functions: the summary (the number live of the number configured),
  the age shown as a time and an age and never changing the state, and the scenarios *Live*, *Dead or
  never started*, *The age never changes the state* and *No orchestrator configured* of *The view
  lists every configured orchestrator across all served spaces*.
- [ ] 3.2 Add the view of the orchestrators to the Mnemo entry (decision 1), the read to the poll, and
  the unchanged-`digest` rule (decision 8); make 3.1 pass. A console that answers `404` hides the
  list and says why (test first).

## 4. The held runs are listed as a table

- [ ] 4.1 Checks first, on pure functions: the rows of the table (run, workflow, space, pid, host,
  since, what), a row selecting its run in the runs view of its space, and the scenarios of *The held
  runs are listed as a table*.
- [ ] 4.2 Add the held-run table to the view (decision 5), read it at the poll, and make 4.1 pass. A
  poll of the held runs that fails keeps the last table marked stale (test first).

## 5. Start, Stop and Beat now are offered by state

- [ ] 5.1 Checks first: the request of each write (its route, `X-CSRF-Token`, `by`, the answer) and
  the state of a control after each outcome (waiting, sending, recorded, refused, failed), for the
  scenarios of *Start, Stop and Beat now are offered by state* and *One click, one write*.
- [ ] 5.2 Add the three writes to `Api.elm` and the control states to the model (decision 6), shown
  only when the orchestrator's state allows; make 5.1 pass.
- [ ] 5.3 Check first: the scenario *A control the console does not offer* and *The session expires*
  of *Start, Stop and Beat now are offered by state*. Then make them pass.

## 6. The page stays usable when the API fails

- [ ] 6.1 Check first, as a test that lists every non-`GET` request the update can produce: the
  scenarios *A write of an orchestrator is refused* and *The first read fails* of *The page stays
  usable when the API fails* in `mnemo-workbench`. Then make it pass.

## 7. The view follows the design system and is tested

- [ ] 7.1 Checks first: the scenarios *Keyboard* and *A colour literal* of *The view follows the
  design system and is tested*, and that every state has a text and status is not colour alone. Then
  use the components of `Studio.DesignSystem` for the view and the controls, and make them pass.
- [ ] 7.2 Check first: a grep of `README.md` for the Heartbeats view (none before the edit). Then the
  README: the view, what it reads, what it writes, what it never writes, and the provisional
  fixtures.

## 8. The open question is resolved

- [ ] 8.1 Resolve the open question of `design.md`: the summary counts the number live of the number
  configured, the total counting every orchestrator the console lists, including the dead ones. Record
  the decision in `design.md` and make the scenario *Several spaces, several orchestrators* pass.

## 9. The live check waits for the console

- [ ] 9.1 When `console-orchestrators` is applied in `poc-graphos`: move the Mnemo pin of the dev
  stack, replace every provisional fixture by the emitted file until `provisional/` is empty, and
  record in `verification.md` each difference of shape found and the decoder change it needed.
- [ ] 9.2 With `devenv up`, in a console that serves several spaces: by keyboard only, start a dead
  orchestrator, stop a live one, ask a Beat now, and read a held run through its row. Record each
  write and the console's answer, and that `mnemo orchestrate status` shows the same orchestrators.
