## Why

The Mnemo page served from montech is slow: the run graph and the panels around it load late, and
panning or simply moving the mouse over the graph stutters. Reading the code shows why. The page does a
full render of everything, much more often than it needs to:

- **Every mouse move over the graph is a full render.** `GraphView.viewSvg` listens to `mousemove` even
  when no drag is in progress. `DragTo` returns the model unchanged in that case, but Elm still calls
  `view` on the next animation frame, so a mouse crossing the graph renders the whole page at 60 Hz.
- **The graph layout is computed in `view`.** `Layout.layout graph` runs inside `GraphView.viewGraph`,
  `DebugView.view` and `State.currentViewport` on every render, together with the `positionById` and
  `statusById` dictionaries. Nothing caches it.
- **The design-system stylesheet is rebuilt as a string on every render.** `App.view` puts
  `Tokens.stylesheet model.theme` (about 220 rules) into a `<style>` node each time.
- **No part of the page is lazy.** No module uses `Html.Lazy` or `Svg.Lazy`. The run list (every run,
  with no limit), the columns, the inspector and the chat drawer are rebuilt and diffed on each render.
- **Each poll replaces equal data with new values.** Every `session.poll` seconds the page sends 5 to 9
  requests: runs, workflows, inbox, orchestrator, orchestrators, plus approvals, backlog, deliveries and
  the selected run. Each answer is decoded again and stored as a new value even when nothing changed. The
  chat adds a 2-second poll while it is open. So even an idle page renders several times per poll period.
  The new values would also defeat any `lazy` added later, because `lazy` compares references.

Each of these costs little alone. Together they scale with the number of runs and the size of the graph,
and the page stops responding. The montech space has many runs, so it shows the problem first.

## What Changes

- **Moving the pointer without dragging no longer triggers an update.** The page listens to `mousemove`
  only while a drag is in progress, and coalesces drag moves to one update per animation frame.
- **The run graph's layout is cached in the model.** It is recomputed only when the graph itself changes,
  not when the viewport, the selection, the theme or a poll changes. The same applies to `positionById`
  and to the DebugView subgraph layout.
- **The stylesheet is rendered once per theme.** It sits behind `Html.Lazy.lazy` keyed on the theme, so
  it is not rebuilt or diffed while the theme stays the same.
- **The heavy subtrees are lazy**: the run list, the graph SVG (edges and nodes), the inspector, the
  config, backlog, deliveries and approvals pages, and the chat drawer. Each one takes only the fields it
  reads.
- **A poll answer equal to the stored value keeps the stored reference.** Runs, workflows, inbox,
  orchestrators, approvals, backlog, deliveries and the run detail are compared before they are stored.
  An idle page then does no visible re-rendering, and the lazy subtrees above stay skipped.
- **The run list draws a bounded window.** It shows the first 100 runs of the filter, with a "Show more"
  control. The counts and the groups are still computed over all runs.
- **A render budget test guards against regressions.** A headless benchmark records the render time and
  the number of `view` calls for a fixture of 500 runs and a 150-node graph. CI fails when a mouse move
  without drag triggers an update, or when an idle poll cycle triggers more than one render.

Not in this change:

- Server-side changes to mnemo, such as ETags, `If-None-Match` or a smaller `/api/runs`. They are proposed
  as follow-up issues in poc-graphos.
- A virtualised list library.
- Moving the graph to canvas or vis-network.
- The graph Studio entry (`src/Main.elm`, `studio.js`).

## Capabilities

### New Capabilities

- `mnemo-render-performance`: render budget of the Mnemo page. It covers the cases where the page must
  not re-render, the caching of derived layout, reference-stable poll results, the bounded run list, and
  the benchmark that enforces them.

### Modified Capabilities

None. The behaviour of `mnemo-workbench` (drag, zoom, fit, poll interval, run list filters) is unchanged.
Only how often and how much it renders changes.

## Impact

- Code:
  - `src/Mnemo/GraphView.elm`: subscribe to pointer events only while dragging; lazy SVG.
  - `src/Mnemo/State.elm`:
    - a `graphLayout` field;
    - a `storeIfChanged` helper used by the `Got*` branches;
    - drag frame coalescing with `Browser.Events.onAnimationFrame`;
    - `currentViewport` reads the cached layout.
  - `src/Mnemo/DebugView.elm`: cached subgraph layout.
  - `src/Mnemo/App.elm`: lazy stylesheet and lazy page sections.
  - `src/Mnemo/RunList.elm`: run window and "Show more".
- Tests:
  - new `tests/Mnemo/RenderBudgetTest.elm`, which checks that an update leaves the model physically equal
    when nothing changed and that the layout is reused;
  - a `scripts/mnemo/render-bench` headless run, using the existing Playwright/Chromium of the devenv
    shell if present, otherwise an `elm-test` level check only.
- APIs and dependencies: no API change and no new Elm package (`Html.Lazy` and `Svg.Lazy` are in the
  core packages already used).
- Users: the page should feel instant on montech. Run lists longer than 100 show a "Show more" button.
