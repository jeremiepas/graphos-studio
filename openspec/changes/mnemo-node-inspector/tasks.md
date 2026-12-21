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

## 3. The trace (after poc-graphos `step-run-trace-route` is merged)

- [ ] 3.1 Copy `step-run-trace.json` and `step-run-trace-sizes.json` byte for byte from
      `poc-graphos` `mnemo/test/fixtures/console-api/` into `tests/Mnemo/fixtures/`, and list them
      in `.scripts/mnemo-fixture-check.sh`. Verify: the script passes with `POC_GRAPHOS_DIR` set.
- [ ] 3.2 Write failing decoder tests for `Decode.stepRunTrace` on both fixtures (calls, roles,
      reasoning, tool call arguments and output, `truncated`, `unavailable`). Then implement it.
- [ ] 3.3 Add `Api.getStepRunTrace` and the `TraceState` union in `State`. `OpenStepRun` fetches
      the step run and the trace. A late answer for another key is dropped, and a poll never
      refetches. Verify: tests for the late-answer and poll scenarios.
- [ ] 3.4 Render the Trace section in `Inspector.elm`: a `<details>` per call (the last one open)
      with Prompt, Thinking, Tool calls (arguments pretty-printed when they are JSON) and Response.
      Each block is a scrolling `pre`, as text, with a copy action. Add the truncated notes, the
      unavailable state (the reason, the metadata tool calls, the `trace.mode: content` hint), a
      Reload trace button and the kept "Open the trace ↗" link. Verify: app tests for the content,
      metadata-only, markup-as-text and route-failure scenarios.

## 4. Finish

- [ ] 4.1 Bump `dev-stack/pins.json` mnemo to the merge commit of `step-run-trace-route` and run
      `devenv tasks run dev-stack:fetch`. Verify: `devenv tasks run dev-stack:check` passes.
- [ ] 4.2 Check in the browser on the dev stack, with a run whose space has `trace.mode: content`:
      open a node, read a call, close the inspector, close the run, and use Escape twice. Take
      screenshots for the PR, and adjust the side width (design decision 8) if the text is cramped.
- [ ] 4.3 Update the README Mnemo section. Rebuild `public/studio.js` the way the repo does. All
      tests are green and `openspec validate mnemo-node-inspector --strict` passes.
