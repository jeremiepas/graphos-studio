## Context

The Mnemo page (`src/Mnemo/Main.elm`, built to `public/mnemo/mnemo.js`) is a single Elm program. Its
`view` builds the whole page on every message. Elm's runtime calls `view` once per animation frame after
any `update`, even when the returned model equals the previous one. Nothing in the page uses `Html.Lazy`,
so every render rebuilds and diffs the full virtual DOM:

- the stylesheet string, from `Tokens.stylesheet`;
- the run columns, with all runs;
- the graph layout and its SVG;
- the inspector and the chat.

Render triggers measured from the code:

| Trigger | Frequency | Source |
|---|---|---|
| `mousemove` over the graph | up to 60/s, also without a drag | `GraphView.viewSvg` → `DragTo` |
| Poll answers | 5–9 answers every `session.poll` s | `State.update` `Poll` |
| Chat poll | every 2 s while open | `PollChat` |
| Resize, keys, wheel | on event | subscriptions |

Each render runs `Layout.layout graph` up to twice (`viewGraph` and, when no viewport is stored,
`currentViewport`). It also builds two `Dict`s, the stylesheet string, and the rows of every run.

## Goals / Non-Goals

**Goals:**

- A mouse move without a drag costs zero renders.
- An idle poll cycle costs zero DOM changes.
- Layout runs once per graph.
- A page with 500 runs and a 150-node graph stays responsive: a pan frame under 16 ms on a mid-range
  laptop.
- Behaviour unchanged, except "Show more" in the run list.

**Non-Goals:**

- Server-side caching or ETags in mnemo; that goes to a poc-graphos issue.
- Changing the renderer: SVG stays.
- Optimising the graph Studio entry.

## Decisions

### D1. Attach `mousemove` and `mouseup` only while dragging

`viewSvg` adds the `mousemove` and `mouseup` handlers only when `model.graphDrag /= Nothing`. During a
drag, the page tracks the pointer through `Browser.Events.onMouseMove` and `onMouseUp` subscriptions, so
a drag that leaves the SVG still ends cleanly.

- Rejected: keep the handler and return the model unchanged. That is today's code, and Elm still renders.
- Rejected: `Html.Events.custom` with a failing decoder when not dragging. The decoder cannot see the
  model, so the handler would have to carry the drag state anyway. Attaching it conditionally is simpler.

### D2. Coalesce drag moves per animation frame

`DragTo` only accumulates the delta in `model.pendingPan`. A `Browser.Events.onAnimationFrame`
subscription, active only while `pendingPan /= (0,0)`, applies it in one step.

- Rejected: no coalescing. Some browsers fire more than one move per frame.
- Rejected: throttling with `Process.sleep`. It adds latency and is still not aligned with frames.

### D3. Cache the layout in the model

The model gets a `graphLayout : Maybe { graph : Graph, layout : Layout, positions : Dict String
NodePosition }` field. A single `setGraph` helper sets it on every write of `model.graph`. `setGraph`
keeps the cache when the new graph is equal (`==`) to the cached one. `viewGraph`, `DebugView` and
`currentViewport` read the cache. A test makes sure `Layout.layout` is not imported by any `*View`
module.

- Rejected: `Html.Lazy.lazy2 viewGraph graph viewport`. It skips the view but still recomputes the
  layout for `currentViewport` in `update`, and breaks on every poll that rebuilds the graph value.
- Rejected: memoising by run key. A run's graph grows while it runs, so the key does not identify the
  layout.

### D4. Store a poll answer only if it changed

The page gets a generic `keepIfEqual : a -> a -> a` (`if new == old then old else new`). Every
`Got*` (Ok) branch of a polled resource uses it. Elm's `==` is structural and cheap compared with a
render: the run list is a few hundred records. Keeping `old` preserves the reference, so the
`Html.Lazy` checks in D5 succeed.

- Rejected: comparing a hash or `updated_at`. Not every endpoint has one, and the console API is
  unchanged by design.
- Rejected: ETags. They need mnemo changes; that is a follow-up.

### D5. Lazy sections with narrow arguments

Each heavy section moves behind `Html.Lazy.lazyN` or `Svg.Lazy.lazyN`. Its arguments are the exact
fields it reads (for example `lazy4 viewRunsContent runs filter selectedRun now`), never the whole
model, because any model update makes a new model record.

`model.now` changes every poll, so the relative-time labels would defeat the lazy check. The run list
therefore takes `now` rounded to the minute, which matches the precision the labels already show.

The stylesheet becomes `lazy viewStylesheet theme`.

- Rejected: `lazy view model` at the top. The model changes on every message, so the check never
  succeeds.

### D6. Bounded run list

`RunList` draws `List.take model.runWindow visible`, starting at 100, plus "Show more". The selected
run is appended when it falls outside the window. Counts and groups are computed over `visible`, as
today.

- Rejected: a virtual scroll with measured row heights. It needs ports and JS, and the rows have
  variable height (groups). The bounded window covers the real case.

### D7. Render budget check

`tests/Mnemo/RenderBudgetTest.elm` (elm-test) checks the pure parts:

- `update (DragTo …)` with no drag is a no-op: no command and `model == before`;
- `keepIfEqual` keeps the reference;
- `setGraph` with an equal graph keeps the layout.

`scripts/mnemo/render-bench` covers the DOM side. It opens `public/mnemo/index.html` against the
fixture server with the Chromium of the devenv shell, and counts:

- the `requestAnimationFrame` renders, through a patched `_Browser_requestAnimationFrame` counter
  injected by the bench page;
- the DOM mutations, through a `MutationObserver`.

It does this for two cases: a hover sweep, and an idle poll cycle. The bench runs in CI only when
Chromium is available, and is skipped with a message otherwise. The elm-test part always runs.

## Risks / Trade-offs

- **`==` on large values costs CPU.** The run list is small in practice, but the comparison runs every
  poll. → Measure in the bench. If it is heavy, compare `(key, status, updated_at)` tuples first.
- **A lazy argument that is too wide makes the lazy check useless.** Nothing breaks, it is just slower.
  → The bench catches it: an idle poll then mutates the DOM.
- **A lazy argument that is too narrow shows stale UI.** That is a real bug. → Each lazy call takes
  exactly the record fields its function reads. The view tests keep asserting the rendered content
  after changes.
- **Window-level drag subscriptions** could leave a drag stuck if `mouseup` is missed (for example
  after an alt-tab). → Also end the drag on `visibilitychange` and on `blur`.
- **"Show more" hides old runs.** → The filter counts still show the total, and a search filter goes
  across all runs.

## Migration Plan

Front-end only. Ship it as one PR built with the usual `devenv` bundle, and check it on montech by
opening the Mnemo page with the real space. Rollback is reverting the PR. No data or API change.

## Open Questions

- Is it worth asking poc-graphos for ETags and `If-None-Match` on the polled routes, to also save the
  decode and the bandwidth? Deferred to a follow-up issue there; this change does not depend on it.
- Should the run window size (100) be a page setting? Defer until someone needs more.
