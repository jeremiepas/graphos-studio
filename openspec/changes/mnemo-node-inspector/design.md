## Context

`Mnemo.GraphView.viewGraph` draws a two-column grid, `.mnemo-graph-layout` (graph, then a 300 px
`.mnemo-graph-side` at ≥ 1100 px), and the side column always holds `viewStepRun`: a hint, a
notice, or the panel (status, attempt, tokens, reason, rerun, trace link, output). `State` holds
`stepRunKey`, `stepRun` and `stepRunNotice`; `OpenStepRun key` fetches `/api/step-runs/<key>`.
`selectRun` resets all of it; nothing sets `selectedRun` back to `Nothing` except a space switch
(`State.elm:340`). The run's board (`runDetail.steps`, each with `status`) is polled. Read on `main`
`c25984e`, 2026-12-21.

## Goals / Non-Goals

**Goals:** an inspector that explains one step run (status, timing, the run's progress, and the
trace's calls) and close controls for the inspector and the run, with no new Elm dependency.

**Non-Goals:** the action rail and debug graph of `mnemo-node-view`; nodes without a step run;
choosing among several step runs of a fan-out (latest only, as today); streaming.

## Decisions

**1. A new module `Mnemo.Inspector` renders; `State` keeps the state.** This follows the repo's
split (`GraphView`, `RunList` render, `State` updates). `viewStepRun`, `viewOutput`,
`viewTraceLink` and `viewStepRerun` move into it. Alternative: grow `GraphView.elm` (889 lines)
further. Rejected because it mixes graph drawing with text-heavy panels.

**2. Trace state is a `RemoteData`-like union keyed by step run.**
`stepRunTrace : TraceState` with `NotAsked | Loading String | Loaded String StepRunTrace | Failed
String Notice`, where the key is the step run. A response whose key differs from `stepRunKey`
(another node opened, or the inspector closed) is dropped. Alternative: a `Maybe` plus a notice,
as `stepRun` does today. Rejected because it cannot tell a late answer from a current one.

**3. The fetch happens on open, never on poll.** `OpenStepRun` fetches the step run and the trace
together (`Cmd.batch`). The poll recomputes Progress from `runDetail` only. The trace of a running
step run is a snapshot, and a "Reload trace" button refetches it. Alternative: refetch on every
poll while running. Rejected because it pulls up to 2 MiB every poll.

**4. Calls are collapsible with `<details>`/`<summary>`, the last one `open`.** These are native
elements, keyboard-accessible, and need no message per toggle. Alternative: an expanded-set in the
model. Rejected because it brings state and messages for no gain. A poll does not re-render the
trace (its view takes only the trace), so the open state the browser keeps survives.

**5. Text as text.** Every block is `pre [] [ text s ]` with `white-space: pre-wrap`, a max height
and scrolling, plus `UI.copyButton`. Arguments are pretty-printed only when they decode as JSON,
and are otherwise shown raw. No Markdown rendering: a model's Markdown stays readable as raw text,
and a renderer would be a new dependency and an injection surface.

**6. Progress from the board, by status buckets.** passed / failed / running / waiting (approval
or question) / not started (pending, queued, skipped counted as not started unless the status
vocabulary in `Mnemo.Status` names them otherwise; the mapping is the one `Status.tone` uses). The
bar segments carry a text label and a pattern or border, so colour is not the only cue.
"Step n of N" uses the order of `runDetail.steps`.

**7. Closing.** `CloseInspector` clears `stepRunKey`, `stepRun`, `stepRunNotice` and sets the trace
to `NotAsked`, then focuses the node's element (`Browser.Dom.focus` on an id per node).
`CloseRun` sets `selectedRun = Nothing` and clears what `selectRun` resets, then focuses the run's
row. Escape is handled by a `keydown` decoder on the inspector and on the graph viewport, which
already has a key decoder (`graphKeyDecoder`), not by a global listener. This way Escape in a
text field of a decision form keeps its native meaning. Alternative: a global `Browser.Events`
listener. Rejected because it competes with dialogs (`Studio.DialogFocus`).

**8. Layout.** The side column renders only when the inspector is open; otherwise
`.mnemo-graph-layout` gets a modifier class with one column. The side column widens from 300 px to
`minmax(360px, 40%)` at ≥ 1100 px, because trace text is unreadable at 300 px. This width is
assumed, not measured, and should be checked in the browser during the run.

**9. Decoding.** `StepRunDetail` gains `started : Maybe Posix` and `ended : Maybe Posix` (the route
already answers them). `Decode.stepRunTrace` mirrors mnemo's `step-run-trace-route` shape. Optional
fields use `D.maybe`/`optional` so a field mnemo adds later does not break decoding. Decoder tests
run on the copied fixtures.

**10. Focus mode, width and wrapping (after a trial on a 14-step run).** While a run is selected
the spaces and runs columns are not rendered; the run's ✕ and Escape bring them back. The detail
grid is one column (graph, then proposal and thread). The inspector is `clamp(380px,32vw,520px)`
beside a graph of `minmax(480px,1fr)`. `Layout.layout` wraps a chain of more than 5 layers (and
more than twice the widest row count) into snake bands of equal width, a pure change that keeps
edges between node centres correct; the viewport height is `min(content at the width-fit scale,
70vh)`, re-measured until it settles. Labels cut at 18 characters with a `<title>`. Durations over
a day read in days and hours. The 360px/40% width of decision 8 is replaced by this.

## Risks / Trade-offs

- [mnemo route not merged yet] → order the tasks so close and inspector layout land first; the
  trace tasks start once the fixtures exist in `poc-graphos`.
- [Default trace mode is `sizes`, so most runs show no content] → the unavailable state says that
  plainly and names `trace.mode: content`; that is configuration, not this change.
- [Large traces slow the DOM] → collapsed calls; the `<details>` body still renders, which is
  acceptable at ≤ 2 MiB (assumed). If it is not, render the body only for open calls in a follow-up.
- [Conflict with `mnemo-node-view`'s MODIFIED requirements] → noted in the proposal. Whichever
  archives second rebases its delta.

## Migration Plan

UI only. Bump `dev-stack/pins.json` mnemo to the merge commit of `step-run-trace-route` so
`devenv up` serves the route.

## Open Questions

None blocking.
