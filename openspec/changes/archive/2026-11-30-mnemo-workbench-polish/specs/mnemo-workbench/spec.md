## ADDED Requirements

### Requirement: The run list is compact and filterable

Each run row SHALL show the run's short id (the last `|`-separated segment of `key`), with the full
`key` as a tooltip and in a copy action. It SHALL show the start time relative to now (for example
`12 min ago`) with the absolute UTC time as a tooltip, and the duration from `started` to `ended`,
or the time elapsed since `started` for a run without `ended`. The page SHALL offer a status filter
with the choices all, running, waiting, failed and passed, each with the number of runs it would
show. The filter SHALL hide only rows and never change what is fetched. Each workflow header SHALL
show the workflow's run count and the sum of the token totals its runs report; a total that no run
reports SHALL show `—`. The filter choice SHALL be kept while the page is open and SHALL reset to
all on reload.

#### Scenario: A finished run

- **WHEN** a run started at `14:04:40Z` and ended at `14:33:15Z`
- **THEN** its row shows the duration `28 min 35 s`, the start relative to now, and the absolute
  start time as a tooltip

#### Scenario: Filter on failed

- **WHEN** the space holds two failed and five passed runs and the person picks failed
- **THEN** the filter shows `failed (2)`, only the two failed rows are visible, and the polling
  is unchanged

#### Scenario: Short id

- **WHEN** a run's key is `run|graphos-studio|openspec-release-20261126T140440-c4f3`
- **THEN** the row title is `openspec-release-20261126T140440-c4f3` and the copy action copies the
  full key

#### Scenario: Workflow totals without reported tokens

- **WHEN** none of a workflow's runs reports `tokens`
- **THEN** its header shows the run count and `—` for the token totals

### Requirement: Notices are dismissible banners with details

A failed or partial read SHALL show a banner with a level (info, warning or error), a title that
names the route and the kind of failure (for example `/api/runs did not decode`), and the full
error text folded under a Details toggle with a copy action. The banner SHALL offer Retry and
Dismiss. The run list and the graph SHALL stay visible and usable below the banner. A dismissed
banner SHALL stay hidden until the same route fails with a different error text. The banner SHALL be
announced to assistive technology (`role="alert"` for error, `role="status"` otherwise).

#### Scenario: A decode error

- **WHEN** `/api/runs` answers a body that does not decode
- **THEN** the banner title is `/api/runs did not decode`, the decode text is in Details, and the
  runs shown before stay visible below

#### Scenario: Dismiss and fail again

- **WHEN** the person dismisses the banner and the next poll fails with the same error
- **THEN** the banner stays hidden; and **WHEN** a later poll fails with a different error
- **THEN** the banner shows again

### Requirement: The page follows the theme the person chose

The page SHALL start in the theme stored under `graphos-studio:theme` in the browser storage. If
nothing is stored, it SHALL use the system's `prefers-color-scheme`. The header SHALL offer a toggle
between light and dark that applies at once and stores the choice under the same key, so the graph
Studio and the Mnemo page share it. Storage that is unavailable SHALL NOT fail the page. Every
interactive element SHALL show a visible focus outline from the `focus` token. Every status colour
used as text or a badge background SHALL have a contrast ratio of at least 4.5:1 with the text
drawn on it, in both themes.

#### Scenario: System dark, nothing stored

- **WHEN** nothing is stored and the system prefers dark
- **THEN** the page opens in the dark theme

#### Scenario: Toggle

- **WHEN** the person switches to light
- **THEN** the page is light at once and `graphos-studio:theme` holds `light`

#### Scenario: A low-contrast status colour

- **WHEN** a status token's contrast with its text is under 4.5:1 in either theme
- **THEN** the contrast test fails

### Requirement: The run graph can be zoomed and panned

The graph SHALL be drawn in a viewport that the person can zoom (zoom-in and zoom-out buttons, and
Ctrl or ⌘ with the wheel) between 25% and 400%, and pan (drag, or the arrow keys when the graph has
focus). A "fit" action SHALL scale and center the whole graph in the viewport, and the graph SHALL
be fitted when a run is first selected. The zoom and pan SHALL be kept when the run's statuses are
polled again, and reset when another run is selected. The selected node's step run SHALL be shown
in a side panel next to the graph on a wide screen, and below the graph on a narrow screen. The
legend SHALL list every status the graph can show and the implied-edge style.

#### Scenario: A large workflow

- **WHEN** a run with 16 steps over 9 layers is selected
- **THEN** the graph is fitted so every node is visible without scrolling the page

#### Scenario: Polling keeps the view

- **WHEN** the person has zoomed to 200% and a poll changes a step's status
- **THEN** the zoom and pan stay and only the node's colour and label change

#### Scenario: Keyboard pan

- **WHEN** the graph has focus and the person presses the right arrow key
- **THEN** the view moves right by a fixed step

#### Scenario: Side panel

- **WHEN** the viewport is at least 1100 px wide and the person clicks a node with a step run
- **THEN** the step run's status, attempt and tokens show in a panel to the right of the graph
