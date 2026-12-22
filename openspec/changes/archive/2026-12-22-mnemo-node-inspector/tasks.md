## 1. Close the inspector and the run (no mnemo dependency)

- [x] 1.1 Write failing tests in `tests/Mnemo/` (State/App tests): `CloseInspector` clears the
      step run, its notice and its key and keeps the viewport; `CloseRun` clears the selected run
      and everything `selectRun` resets; a `GotStepRun` for a closed key is dropped. Verify:
      `npx elm-test` (or the repo's test task) fails on them.
- [x] 1.2 Add `CloseInspector` and `CloseRun` to `Mnemo.State`, with focus return through
      `Browser.Dom.focus` (an id per node and per run row). Verify: 1.1 passes.
- [x] 1.3 Add a close ✕ to the graph header ("Close the run") and render the side column only
      when a step run is open, with a one-column layout modifier in `Tokens.elm`. Verify: the app
      test renders no side column with no node open, and the ✕ is present.
- [x] 1.4 Add Escape handling: the inspector's keydown closes it, and the graph viewport's existing
      key decoder closes the run when no inspector is open. Verify: a test sends Escape twice and
      reaches the run list.

## 2. The inspector: Status and Progress

- [x] 2.1 Write failing decoder tests: `StepRunDetail` decodes `started`/`ended` from the existing
      `step-run.json` fixture, and a missing `ended` decodes. Then make them pass in `Decode.elm`.
- [x] 2.2 Write failing tests for a pure `Inspector.progress` (buckets and "step n of N") on a board
      of 9 steps (3 passed, 1 failed, 1 running, 4 not started). Then implement it, with buckets
      that follow `Mnemo.Status`.
- [x] 2.3 Create `src/Mnemo/Inspector.elm`: header (step, badge, ✕), the Status section (duration
      or running-for, tokens, the model and tool call counts of the summary), and the Progress
      section (text and a bar not told apart by colour alone). Move `viewStepRun`, `viewOutput`,
      `viewTraceLink` and `viewStepRerun` out of `GraphView.elm`. Mark the selected node in the
      SVG. Verify: the app tests for the passed and running scenarios, and the existing rerun and
      output tests stay green.

## 3. Finish

The trace of a step run moved to the change `mnemo-node-chat` (2026-12-21): the person asked for the
live chat of the selected node under the graph instead of a Trace section in the inspector.

- [x] 3.1 Check in the browser on a real run: open a node, close the inspector, close the run,
      Escape twice. Done on 2026-12-21 on `openspec-release-20261201T124917-e8d2` (headless
      screenshots, port 7496).
- [x] 3.2 Update the README Mnemo section (done 2026-12-22, "Node inspector, Decision and node chat"). All tests are green and
      `openspec validate mnemo-node-inspector --strict` passes.
