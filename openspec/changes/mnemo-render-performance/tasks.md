## 1. Baseline

- [ ] 1.1 Add a 500-run and 150-node fixture under `tests/Mnemo/fixtures/render-budget/`. It is
      generated, not copied from mnemo: these are not console API fixtures. Verify: the decoders accept
      it.
- [ ] 1.2 Write `scripts/mnemo/render-bench` (hover sweep and idle poll cycle; it counts renders and DOM
      mutations) and record today's numbers in the PR description. Verify: it runs in `devenv shell`
      and prints both counts.

## 2. Pointer events

- [ ] 2.1 Write failing tests in `tests/Mnemo/RenderBudgetTest.elm`: `DragTo` without a drag gives no
      command and the same model.
- [ ] 2.2 In `GraphView.viewSvg`, attach `mousemove` and `mouseup` only while dragging. Add
      window-level `onMouseMove` and `onMouseUp` subscriptions during a drag, and end the drag on
      `blur` and `visibilitychange`. Verify: the tests pass and the bench's hover sweep counts 0
      renders.
- [ ] 2.3 Coalesce the drag deltas into `pendingPan`, applied on `onAnimationFrame`. Verify: a test
      with 5 `DragTo` events and one frame gives one pan equal to their sum.

## 3. Layout cache

- [ ] 3.1 Write failing tests: `setGraph` with an equal graph keeps the cached layout; a changed graph
      recomputes it.
- [ ] 3.2 Add `graphLayout` to the model and route every write of `model.graph` through `setGraph`.
      Make `viewGraph`, `DebugView` and `currentViewport` read the cache. Verify: `grep -n
      "Layout.layout" src/Mnemo/*View.elm` is empty and the tests pass.

## 4. Reference-stable poll answers

- [ ] 4.1 Add `keepIfEqual` and a test that it returns the old reference when the values are equal.
- [ ] 4.2 Use it in every polled `Got*` (Ok) branch: runs, workflows, inbox, orchestrator(s),
      approvals, backlog, deliveries, run and proposal. Verify: the existing State tests still pass.

## 5. Lazy sections

- [ ] 5.1 Render the stylesheet with `lazy viewStylesheet theme` in `App.view`.
- [ ] 5.2 Make the run list, graph SVG (edges and nodes), inspector, config, backlog, deliveries and
      approvals pages, and chat drawer lazy, each with narrow arguments. The run list gets `now`
      rounded to the minute. Verify: the existing view tests pass, and the bench's idle poll cycle
      counts 0 DOM mutations.

## 6. Bounded run list

- [ ] 6.1 Write failing view tests: 500 runs draw 100 rows with counts of 500; "Show more" adds 100; a
      selected run outside the window is drawn.
- [ ] 6.2 Implement `runWindow` and "Show more" in `RunList`. Verify: the tests pass.

## 7. CI and check on montech

- [ ] 7.1 Run `RenderBudgetTest` in CI with the other elm-tests, and `render-bench` when Chromium is
      available (skipped with a message otherwise). Verify: a deliberate regression makes CI fail.
- [ ] 7.2 Rebuild the bundle and open the Mnemo page on montech with the real space. Record in the PR:
      before and after bench numbers, and a short note on pan and hover smoothness.
- [ ] 7.3 Open a poc-graphos issue proposing ETags and `If-None-Match` on the polled console routes,
      linked from the design's Open Questions.
