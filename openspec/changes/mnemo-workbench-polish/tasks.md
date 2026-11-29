## 1. Preparation

- [ ] 1.1 Rebase on `mnemo-runs-tolerant-decode` once it is merged. Verify: `Run.tokens` is a `Maybe`.
- [ ] 1.2 Move the run list into `src/Mnemo/RunList.elm` and the graph view into
  `src/Mnemo/GraphView.elm` with no change in behaviour. Verify: `elm-test` and `elm-review` pass,
  and the page looks the same.

## 2. Design-system components

- [ ] 2.1 Add `banner`, `segmented`, `iconButton` and `copyButton` to `Components.elm`, and their
  classes to the token stylesheet. Verify: `elm make` compiles and the token lint passes.
- [ ] 2.2 Add `tests/DesignSystem/ContrastTest.elm` for every status colour pair in both themes, and
  fix the token values that fail. Verify: the test passes, and it fails when a pair is made
  low-contrast on purpose.

## 3. Run list

- [ ] 3.1 Add `Format.shortRunId`, `Format.relative` and `Format.duration`, with tests for the
  scenarios *A finished run* and *Short id*. Verify: `FormatTest` passes.
- [ ] 3.2 Render the compact row (short id, relative start with tooltip, duration, copy key).
  Verify: an `AppTest` case on the `runs.json` fixture.
- [ ] 3.3 Add the status filter with counts and the workflow header totals. Verify: `AppTest`
  cases for *Filter on failed* and *Workflow totals without reported tokens*.

## 4. Notices

- [ ] 4.1 Replace `App.notice` with `banner` (title, Details, copy, Retry, Dismiss, role). Verify:
  an `AppTest` case for *A decode error*.
- [ ] 4.2 Keep the dismissed `(route, error)` pairs. Verify: an `AppTest` case for *Dismiss and fail
  again*.

## 5. Theme

- [ ] 5.1 Pass `storedTheme` and `prefersDark` from `boot.js` as flags (storage wrapped in
  try/catch) and add the `saveTheme` port. Verify: the page opens dark with a dark system and
  nothing stored.
- [ ] 5.2 Add the header toggle. Verify: switching updates the page and the key, and the graph
  Studio opens in the same theme.

## 6. Graph

- [ ] 6.1 Add `Layout.Viewport`, `fit`, `zoomAt` and `pan`, with `tests/Mnemo/LayoutTest.elm`
  (fit of a 16-node layout, zoom limits 25%–400%, pan step). Verify: the tests pass.
- [ ] 6.2 Wire zoom buttons, Ctrl/⌘ + wheel, drag, arrow keys and fit. Keep the viewport on poll and
  reset it on a new run. Verify: an `AppTest` case for *Polling keeps the view*, and a manual check
  with a 16-step run.
- [ ] 6.3 Move the step-run panel to the side at 1100 px and wider, and complete the legend.
  Verify: a manual check at 1280 px and at 800 px.

## 7. Gates

- [ ] 7.1 Run `elm-test`, `elm-review`, both optimized builds and the token lint. Verify: all pass.
- [ ] 7.2 Run `devenv up`, open the Mnemo page in the `graphos-studio` space in both themes, and
  record screenshots in the pull request. Verify: the screenshots are attached.
