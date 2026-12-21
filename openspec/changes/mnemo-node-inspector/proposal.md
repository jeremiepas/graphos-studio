## Why

On the Mnemo page, clicking a node of a run's graph fills a 300 px "Step run" panel with the status,
the attempt, the card and prompt tokens, the output and a link, "Open the trace ↗", to the
console's step-run page in another tab (`src/Mnemo/GraphView.elm` `viewStepRun`, read 2026-12-21
on `main` `c25984e`). To know *why* a node passed, failed or took 40 k tokens, meaning what it was
asked, what the model thought and which tools it called, a person leaves the page. The graph and
the panel cannot be closed either: once a run is selected, the run list stays squeezed beside them.

On 2026-12-21 the person asked to keep the graph as it is, to be able to close it, and to see a
node's status, its progress figures and what happened inside it (prompt, thinking, tool calls) when
they click it. mnemo is getting the JSON that this needs: `poc-graphos` `step-run-trace-route` adds
`GET /api/step-runs/<step-run>/trace`.

**Hypothesis, not a result:** with the trace on the page, a person can explain a node's result
without the console tab. Nothing here is measured.

## What Changes

- **The step-run panel becomes a node inspector.** A click (or Enter) on a node with a step run
  opens the inspector beside the graph (below it on a narrow screen). It has a header (step, status
  badge, close ✕) and three sections:
  - **Status**: status, reason, attempt, started, ended and duration (or "running for …"),
    card and prompt tokens, and the number of model and tool calls from the trace summary.
  - **Progress**: the run's progress (how many steps passed, failed, are running or waiting, out of
    the total), with this node's place in it.
  - **Trace** (moved to `mnemo-node-chat` on 2026-12-21; the inspector keeps the summary and the link): fetched from the new route when the inspector opens a step run. It shows one
    collapsible entry per model call in order, each with its duration and tokens, its **prompt**
    (the messages and their roles), its **thinking** (the reasoning), its **tool calls** (name,
    arguments, output) and its **response**. When the content is not available it shows the
    console's reason, and that content needs `trace.mode: content`. Text is rendered as text and
    long blocks scroll; each block has a copy action.
  - The output, rerun, requeue and "Open the trace ↗" link stay, moved into the inspector.
- **Close.** The inspector's ✕ (or Escape when focus is in it) closes it and gives the graph the
  full width. A ✕ on the graph view (or Escape on the graph with no inspector open) clears the
  selected run, so the run list takes the page again. Closing writes nothing and stops the
  inspector's fetches.
- **BREAKING (UI): the run's conversation is removed from the run view for now.** On 2026-12-21 the
  person found the thread under the graph unusable and asked to remove it. Its inline answer and
  approve controls go with it; questions and gates are answered from the console's inbox or the CLI
  until the action rail of `mnemo-node-view` returns them in the inspector.
- **Fixtures from mnemo.** `step-run-trace.json` and `step-run-trace-sizes.json` are copied byte for
  byte from `poc-graphos` `mnemo/test/fixtures/console-api/` and checked by
  `.scripts/mnemo-fixture-check.sh`. The dev-stack mnemo pin moves to the merge commit.

Not in this change: the action rail, Stop/Run/Negotiate and the dependency graph of
`mnemo-node-view` (that change stays open and builds on this inspector; its MODIFIED requirements
must be rebased on the ones changed here); opening a node that never ran; live streaming of a trace;
editing anything.

## Capabilities

### New Capabilities

- `mnemo-node-inspector`: the inspector a node of the run graph opens: its sections, the trace
  view and its unavailable states, and how the inspector and the graph view are closed.

### Modified Capabilities

- `mnemo-new-proposal`: removes *The thread follows the run as it passes*, *The thread shows the
  brainstorm and the proposal texts* and *A question or a gate is shown with an inline answer or
  approve control*.
- `mnemo-workbench`: *The graph of a run is drawn read-only from its route* (a node with a step run
  opens the node inspector instead of showing three fields) and *The run graph can be zoomed and
  panned* (the side panel is the inspector, it can be closed, and the graph view can be closed).

## Impact

- **Code**: `src/Mnemo/GraphView.elm` (loses `viewStepRun`, gains the close control), a new
  `src/Mnemo/Inspector.elm` (the inspector and the trace view), `src/Mnemo/State.elm` (close
  messages, trace fetch, Escape), `src/Mnemo/Api.elm` (`getStepRunTrace`), `src/Mnemo/Decode.elm`
  (the trace and the step run's `started`/`ended`), `src/Studio/DesignSystem/Tokens.elm` (styles),
  `tests/Mnemo/**`, `tests/Mnemo/fixtures/`, `.scripts/mnemo-fixture-check.sh`,
  `dev-stack/pins.json`, `README.md`. No new Elm dependency.
- **Depends on** `poc-graphos` `step-run-trace-route` being merged; the trace tasks start after it,
  and the close and inspector-layout tasks do not wait.
- **Security**: prompts, reasoning and tool outputs are text a model or a program wrote. They are
  rendered as text nodes, never as HTML or Markdown, and links in them are not made clickable.
- **Size**: a trace answer is bounded by mnemo's `trace.max_bytes_per_step` (default 2 MiB, read
  from the configuration, not measured). It is fetched once per opened step run and never polled.
