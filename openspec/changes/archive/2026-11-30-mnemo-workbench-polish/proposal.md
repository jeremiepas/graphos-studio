## Why

The Mnemo page works but is hard to read once a space has more than a few runs. On 2026-11-26 the
`graphos-studio` space had an `openspec-release` run with 16 step runs, and the page showed:

- **Run rows**: a full key (`run|graphos-studio|openspec-release-20261126T140440-c4f3`), two raw ISO
  timestamps, no duration and no filter. Finding the failed run means reading every row.
- **Notices**: one long sentence with an Elm decode dump inline (`App.notice`) and a Retry button.
  The error cannot be dismissed or copied, and the run list sits underneath it.
- **Theme**: the page is always `Light` (`App.initialModel`). It ignores the system preference and
  the `graphos-studio:theme` choice the graph Studio already stores.
- **Graph**: a fixed-size SVG. A 16-step workflow overflows and cannot be zoomed, and the step-run
  panel opens below the graph, out of view.

Now is a good time: `mnemo-runs-tolerant-decode` brings the runs back to the page, and the
`design-system-catalogue` change will show these components on their own, so they should be in
good shape first.

## What Changes

- **Run list**: rows show the short run id (the key's last segment, full key on hover and copy), a
  relative start time with the absolute time as a tooltip, the duration (or the time elapsed for a
  run still going), and a status filter (all / running / waiting / failed / passed) with counts. Each
  workflow header shows the run count and the sum of its known token totals.
- **Notices**: a banner component with a level (info / warning / error), a short title naming the
  route, the details folded under a "Details" toggle with a copy button, Retry, and Dismiss. The run
  list stays visible below. A dismissed notice comes back if the same route fails again with a
  different error.
- **Theme and accessibility**: the page starts from the stored `graphos-studio:theme`, otherwise
  from `prefers-color-scheme`, and has a light/dark toggle in the header that stores the choice under
  the same key. Every interactive element has a visible focus ring, and the status colours meet
  WCAG AA contrast (4.5:1) on both themes, checked by a test on the tokens.
- **Graph**: zoom (buttons and Ctrl/⌘ + wheel), pan (drag and arrow keys), "fit to view", a legend
  with every status and the implied-edge style, and a side panel for the selected node next to the
  graph instead of below it.

Not in this change: new API routes, new pages, writing to the console (except the space selection,
as before), the design-system catalogue page (`design-system-catalogue`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `mnemo-workbench`: added requirements for the dense, filterable run list, the notice banner, the
  theme and contrast, and graph zoom and pan with a side panel. The existing requirements stay as
  they are, as amended by `mnemo-runs-tolerant-decode`.

## Impact

- `src/Mnemo/App.elm` (run row, workflow header, filter, theme toggle, graph viewport, side panel),
  `src/Mnemo/Format.elm` (relative time, duration, short run id), `src/Mnemo/Layout.elm` (viewport
  transform, fit), `src/Mnemo/Main.elm` and `public/mnemo/boot.js` (stored theme and system
  preference as flags), `src/Studio/DesignSystem/Components.elm` (`banner`, `segmented` filter,
  `iconButton`) and `Tokens.elm` (banner and status colours, contrast-safe values).
- Tests: `tests/Mnemo/FormatTest.elm`, `AppTest.elm`, a new `tests/Mnemo/LayoutTest.elm` for the
  viewport, and a new `tests/DesignSystem/ContrastTest.elm`.
- Depends on `mnemo-runs-tolerant-decode` (token totals can be missing). No change in `poc-graphos`.
