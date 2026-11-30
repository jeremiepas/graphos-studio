# Tasks

Each group writes its checks before its code. Every build and test runs through `devenv shell`.
No test reaches a console: the answers come from the fixtures. Decision numbers refer to
`design.md`; requirement and scenario names are those of the two specs. Each group ends with
`devenv tasks run studio:ci` green. Measurements go, with the date and the command, in
`verification.md` of this change. The graph Studio is not changed.

## 1. The contract and the baseline

- [x] 1.1 Record in `verification.md` what the pinned Mnemo of the dev stack serves under `/api` and
  which write routes it has (from its source at the pin), and whether `mnemo/test/fixtures/console-api/`
  exists in `poc-graphos`, with which change. Record which of the routes is `console-start-run`'s
  (`GET /api/workflows`, `POST /api/runs`) and which is `mnemo-decisions`'s (the answer and approve
  writes).
- [x] 1.2 Once `console-start-run` is merged into `poc-graphos` origin/main, copy byte for byte into
  `tests/Mnemo/fixtures/` its `mnemo/test/fixtures/console-api/` files that this page reads:
  `workflows.json`, the `202` answer of `POST /api/runs`, one file per refusal (`403`, `400`, `404`,
  `409`, `503`), and the answer of each question and gate write that `mnemo-decisions` emits. Add a
  step to `studio:ci` that prints the name of every copied file and that the copy matches the file it
  was copied from (check first that the folder is empty on `main` and full on this branch).
- [ ] 1.3 A person's step, read-only on the memory graph of the `graphos-studio` space: for each
  proposal of `mnemo-plan` already started, the time between the moment the `direction` step started
  to wait and the answer, and between the answer and the next resume of its run. Record the figures,
  the number of waits counted and the query, as the baseline of the hypothesis.

## 2. The decoders

- [x] 2.1 Checks first: one decoder test per fixture of 1.2 (the workflows list, the `202` answer, each
  refusal), and a test that a renamed field fails the decoder (scenario *A changed shape*). Record
  whether a new Elm dependency is needed (expected: none).
- [x] 2.2 Add the types and decoders of a workflow entry, a start answer, a refusal and a question or
  gate item to `src/Mnemo/Decode.elm`, and the reads of `GET /api/workflows`, `POST /api/runs` and the
  run's thread to `src/Mnemo/Api.elm`; make 2.1 pass.

## 3. The New proposal panel

- [ ] 3.1 Checks first, on pure functions: the order of the workflows list (configuration order,
  available first, the reason of each), the suggestion of a kebab-case name from a prompt (the scenarios
  *A kebab-case change name is suggested from the prompt*), and the filling of the picker from the
  chosen workflow (the scenarios of *The picker fills the chosen workflow with the prompt*).
- [ ] 3.2 Add the New proposal panel to the Mnemo entry (decision 1), the read of `GET /api/workflows`
  to the poll, the workflow picker, the suggested name and the prompt (decisions 2 and 3); make 3.1
  pass. A console that answers `404` on `/api/workflows` hides the picker and says why (test first).

## 4. The start and its answer

- [ ] 4.1 Checks first: the request of the start (its route, `X-CSRF-Token`, the body, the `by`) and
  the state of the panel after each outcome (waiting, started, refused), for the five scenarios of
  *The page starts the run and shows the answer*.
- [ ] 4.2 Add the start write to `Api.elm` and the panel states to the model (decision 7, the name from
  decision 9); make 4.1 pass. The start control is disabled while sending, so one click sends one
  write.
- [ ] 4.3 Check first: the scenario *A start or an answer is refused* of `mnemo-workbench`, as a test
  that lists every non-`GET` request the update can produce and finds no cancel. Then make it pass.

## 5. The conversation thread

- [ ] 5.1 Checks first, on the run's thread: the order of the steps and each of their statuses (the
  scenarios of *The thread follows the run as it passes*), and the texts the thread shows when a step
  output or a file of the change names them (the scenarios of *The thread shows the brainstorm and the
  proposal texts*).
- [ ] 5.2 Add the conversation thread to the Mnemo entry (decision 1, the run read from decision 4);
  make 5.1 pass. A step that reaches a human gate is marked as waiting, with a text and not by colour
  alone.

## 6. The question and gate controls

- [ ] 6.1 Checks first: the request of each question and gate answer (its route, `X-CSRF-Token`, the
  answer or approve form) and the state of the thread after each outcome (waiting, sending, answered or
  approved, refused, failed), for the scenarios of *A question or a gate is shown with an inline answer
  or approve control*.
- [ ] 6.2 Add the question and gate controls to the Mnemo entry (decision 6), reusing the answer and
  approve forms of `mnemo-decisions` when it is present and providing its own when it is not; make 6.1
  pass.
- [ ] 6.3 Check first: the scenario *The forms are reused when present* of *A question or a gate is
  shown with an inline answer or approve control*. Then make it pass.

## 7. Design system, keyboard and README

- [ ] 7.1 Checks first: the scenarios *Keyboard* and *A colour literal* of *The view follows the design
  system and is tested*, and that an error is rendered next to its control. Then use the components of
  `Studio.DesignSystem` for the panel, the thread and the controls, and make them pass.
- [ ] 7.2 Check first: a grep of `README.md` for the New proposal panel and the conversation thread
  (none before the edit). Then the README: the panel, the thread, what it writes, the copied fixtures,
  and what it never writes.

## 8. The live check

- [ ] 8.1 When `console-start-run` is applied in `poc-graphos` and `mnemo-decisions` is present, move
  the Mnemo pin of the dev stack, and confirm in `verification.md` that every file of
  `tests/Mnemo/fixtures/` copied in 1.2 still matches `poc-graphos` origin/main
  `mnemo/test/fixtures/console-api/`.
- [ ] 8.2 With `devenv up`, in a space made for the check: start `mnemo-plan` from the page with a
  `change` and a `topic`; record in `verification.md` the `202`, the run and its launch, and that the
  thread shows the run. Then answer the `direction` question and approve the accept-proposal gate from
  the thread, and record each write and the console's answer, and that `mnemo status` shows the same
  decisions with their author.
- [ ] 8.3 Two browsers on the same gate: the second answer gets the `409` and shows the first. Record
  it.
- [ ] 8.4 After two weeks of use, repeat the query of 1.3 and record the two figures next to the
  baseline. They are an observation of one person's use, not a result for the hypothesis.
