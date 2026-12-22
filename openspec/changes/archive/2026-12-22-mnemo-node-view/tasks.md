## 1. Before any code

- [ ] 1.1 Record the baseline in the pull request: for one failed node and one waiting gate of a
  real run of the `graphos-studio` space, the clicks and the tools (page, Haskell console,
  terminal) it takes today to rerun the node, to approve the gate and to read what the model
  answered. Verify: the three counts are in the pull request description.

  Not done in this run: it needs a real run of the `graphos-studio` space and a person at the
  page of `origin/main`. The proposal records what those three acts take today (`mnemo-run-controls`
  unmerged, so no way to stop a run from a node; the trace read only in the Haskell console).
- [ ] 1.2 Check the two prerequisites. `mnemo-run-controls` is merged on `origin/main` of this
  repository (`git log origin/main --oneline | grep mnemo-run-controls`), and `poc-graphos`
  `origin/main` serves the trace of a step run under `/api` with a fixture in
  `mnemo/test/fixtures/console-api/` (`git -C ~/Documents/perso/poc-graphos fetch`, then read
  `git show origin/main:mnemo/test/fixtures/console-api/README.md`). Verify: both are true; if one
  is not, stop and say which, without writing a fixture by hand.

  Outcome, read on 2026-12-22: the second holds — `poc-graphos` `origin/main` documents
  `GET /api/step-runs/<step-run>/trace` and serves `step-run-trace.json` and
  `step-run-trace-sizes.json`, which `tests/Mnemo/fixtures/` holds byte for byte
  (`.scripts/mnemo-fixture-check.sh` with `POC_GRAPHOS_DIR` matches both). The first does not:
  `mnemo-run-controls` was never merged on `origin/main` (no commit, no archive entry). Its Elm
  side is therefore carried by this change — `Mnemo.RunControl` gains `CancelRun`, `ResumeRun`,
  `NegotiateStep` and `controlRoute`, `Mnemo.NodeActions` holds the rail's rules and
  `Mnemo.State` one pending control per run — over the console routes mnemo `main` already serves
  (`POST /api/runs/<run>/{cancel,resume}`). No fixture of this change was written by hand.

## 2. The selection of a node

- [x] 2.1 Confirm that no new Elm dependency is needed (`elm.json` unchanged at the end of the
  change). Verify: `git diff origin/main -- elm.json` is empty.
- [x] 2.2 Add `Mnemo.Dependencies`: the ancestors and the descendants of a step over the edges, and
  the blocking ancestors given the statuses (design decision 8). Verify: unit tests over the
  copied `run-graph.json` (`join`: `plan`, `left`, `right` before; `fan`, `after` after) and over
  a cycle-free chain with a failed ancestor.
- [x] 2.3 Replace `stepRun` and `OpenStepRun` in `State.elm` by `selectedStep` and `pickedStepRun`
  (design decision 2); the shown step run is the picked one, else the latest of the step. Make
  every node of `GraphView.elm` selectable by pointer, Enter and Space, mark the selected node by
  more than its colour, and close on Escape with the focus back on the node. Verify: `AppTest`
  cases for the five scenarios of *A node opens its view* and for *A node without a step run* of
  `mnemo-workbench`.

## 3. The node view

- [x] 3.1 Add `Mnemo.NodeView`: the head (step, executor, fan-out, status text), the list of
  attempts and items, and for the shown step run what the node panel of `mnemo-run-controls`
  draws (moved, not copied); remove `viewStepRun`. Lay the rail at the right of the view and above
  its content under 1100 px. Verify: `AppTest` cases for *A passed node* and *A node that never
  ran*; `elm make src/Mnemo/Main.elm` compiles.
- [x] 3.2 Keep the node's status and its rail when the read of the step run fails, with the notice
  and its retry. Verify: an `AppTest` case with a `500` on `/api/step-runs/<step-run>`.

## 4. The rail

- [x] 4.1 Add `Mnemo.NodeActions.actionsFor` (design decision 3), pure, over `controlsFor`.
  Verify: a table test over every run status, every step status, a waiting approval, a waiting
  question, an approval that says changes can be asked, and an unknown status; it covers the six
  scenarios of *The rail offers the actions the node's state allows*.
- [x] 4.2 Draw the rail from `actionsFor`, in the fixed order, each action a labelled button with a
  help text (*Run*: "resumes the run"). Verify: `AppTest` cases for *A running node* and *A
  cancelled run*, and a keyboard walk through the rail.

## 5. Stop, Run, Rerun and Negotiate

- [x] 5.1 Wire *Stop* (confirmation that names the run and says it is cancelled, reason), *Run*
  and *Rerun* (reopened steps from `Mnemo.Dependencies`, replacing the walk of
  `mnemo-run-controls`) to the control posts and the pending control of `mnemo-run-controls`, so a
  control pending in the header disables the rail and the reverse. Verify: `AppTest` cases for the
  five scenarios of *Stop, Run and Rerun are the controls of the run*, each checking the request.
- [x] 5.2 Add the optional `note` to the rerun body in `Api.elm`, and *Negotiate* for a finished
  node: the note field, the reopened steps, the confirmation disabled on a blank note. Show the
  grants of the shown step run (`by`, `at`, `note`), decoded from the copied `step-run.json` and
  `control-rerun.json`. Verify: `AppTest` cases for *Send a passed node back*, *The note of the new
  attempt* and *No note*; a `DecoderTest` case for a grant with and without a note.
- [x] 5.3 For a waiting approval, show *Negotiate* only when the inbox item says changes can be
  asked and the request for changes of `mnemo-decisions` is in the page; it opens that form and
  posts nothing of its own. Verify: an `AppTest` case for *A gate that cannot be sent back*, and
  `Api.writes` holds no new route.

## 6. Accept and Answer

- [x] 6.1 Make the approve and answer forms of the thread functions both views call, over the same
  decisions and the same name in the model (design decision 6). Verify: `ThreadTest` and the
  thread's `AppTest` cases pass unchanged.
- [x] 6.2 Wire *Accept* and *Answer* in the rail, record the step runs decided in this session, and
  offer *Run* after a recorded decision until a poll shows the run held or the step no longer
  waiting. Verify: `AppTest` cases for the four scenarios of *Accept decides the step that waits*.

## 7. Debug

- [x] 7.1 Add `Mnemo.DebugView` in the place of the run graph (design decision 7): the subgraph of
  `Mnemo.Dependencies` laid out by `Layout.elm`, statuses as colour and text, the implied style,
  the blocking steps named, selection of a step, *Back to the run graph* and Escape, the viewport
  of the run graph untouched. Verify: `AppTest` cases for the four scenarios of *Debug shows the
  dependencies of the node*.
- [x] 7.2 Copy byte for byte the trace fixture or fixtures from `poc-graphos` `origin/main`
  `mnemo/test/fixtures/console-api/` with `git show origin/main:<path>` into
  `tests/Mnemo/fixtures/console-api/`, and note the source path and commit in the test that reads
  them. Add `DecoderTest` cases for the trace (calls with messages, response, reasoning and tool
  outputs; a mode without content; unavailable with a reason; no call). Verify: `jq . file` on
  each; the cases fail before 7.3; `.scripts/mnemo-fixture-check.sh` and
  `.scripts/provisional-fixtures.sh` pass.
- [x] 7.3 Decode the trace in `Decode.elm` and add `Api.getTrace` (a read: not in `Api.writes`),
  with `404` as "not served" (design decision 10). Verify: 7.2 passes; an `ApiTest` or `AppTest`
  case checks the route and that `404` gives no failure notice.
- [x] 7.4 Show the dialog in `Mnemo.DebugView` (design decision 9): read when Debug opens, when the
  shown step run changes and on *Reload*; calls numbered in `details`, the last open; every text a
  text node in a `pre`; each case without a dialog said in words; the trace dropped when Debug
  closes. Verify: `AppTest` cases for the seven scenarios of *Debug shows the dialog with the
  model*, among them that no trace is requested before Debug and that `<script>` text is shown as
  text.

## 8. Gates

- [x] 8.1 Run `devenv tasks run studio:ci` (both Elm entries, `elm-test`, `elm-review`, the fixture
  checks and the token lint). Verify: it passes, and the three scenarios of *The view follows the
  design system and is tested* are covered by the suite.
- [ ] 8.2 Against a console built from mnemo `main` with the trace route, on the `graphos-studio`
  space: open a node that never ran, rerun a passed node, negotiate a passed node with a note and
  read the note on the new attempt, accept a waiting gate and run the run from its node, debug a
  delegate step and read its dialog, debug a command step. Verify: each shows the console's
  answer, the next poll shows the new status, and a dialog of the largest trace of the space
  scrolls without the page freezing (else cut each text with a *Show all*, design risks).

  Not done in this run: no console built from mnemo `main` with the trace route was reachable here.
  What stands for it: the trace fixtures are byte-identical to `poc-graphos` `origin/main`
  (checked with `POC_GRAPHOS_DIR`), `DecoderTest` and `DebugViewTest` decode and draw both trace
  shapes and the `404`, and every control's request is asserted in `NodeViewTest`. The walkthrough
  against a real space stays for a person.
- [x] 8.3 Before the archive, copy again the block of *The page stays usable when the API fails*
  from `openspec/specs/mnemo-workbench/spec.md` into the delta and re-apply the sentence on the
  controls of a run and its scenario, so a change archived in between is kept. Update `README.md`
  (the node view, the rail, Debug, and what the page may write). Verify: `openspec validate
  mnemo-node-view --strict` passes and the delta differs from the main spec only by this change.
