# mnemo-workbench Specification

## Purpose
Give the Studio a read-only Mnemo page: one place to switch between the console's spaces, see each
workflow's runs with their status and token use, and draw the workflow of a run as the graph it is,
without leaving the design system or the tests of this project.
## Requirements
### Requirement: The page is a second entry of the Studio bundle

The Studio SHALL build `src/Mnemo/Main.elm` to `public/mnemo/mnemo.js` and SHALL ship
`public/mnemo/index.html` that starts it. `mnemo web --frontend-dir public/mnemo` SHALL serve it at
`/studio/`. The graph Studio's entry (`public/index.html` and `studio.js`) MUST stay unchanged and
serve its own page. The page SHALL read `/api/session` before showing data; a `401` SHALL show a
session-expired message and no data, not an empty space.

#### Scenario: The entry is built

- **WHEN** the Studio CI builds the bundle
- **THEN** `public/mnemo/index.html` and `public/mnemo/mnemo.js` exist, and the graph Studio still
  builds `public/studio.js`

#### Scenario: The console serves the page

- **WHEN** `mnemo web --frontend-dir public/mnemo` is opened at its one-time URL
- **THEN** `/studio/` is the Mnemo page and it reads the session

#### Scenario: No session

- **WHEN** `/api/session` answers `401`
- **THEN** the page says the session expired and shows no run list

### Requirement: The spaces panel switches the console space

The page SHALL list the spaces of `/api/session.spaces` in a left panel and SHALL mark the selected
`/api/session.space`. Selecting another space SHALL post `/api/session/space` with the
`X-CSRF-Token` of the session and the JSON body `{"space": "<name>"}`; on success the page SHALL
replace the runs with those of the new space and clear the selected run; on a failure it SHALL keep
the current list and show the error. The page MUST NOT store the selection anywhere but the console
session. The page SHALL read the poll interval of `/api/session` from `poll_interval`, `poll` or
`poll_seconds`, so the session as mnemo's console sends it (its `console-api` and `console-spaces`
fixtures name `poll_interval`) decodes.

#### Scenario: Switch space

- **WHEN** the session is on `console` and the person selects `graphos-studio`
- **THEN** the page posts the selection and shows the runs of `graphos-studio`

#### Scenario: A refused selection

- **WHEN** the selection answers `404` or `403`
- **THEN** the page keeps the current runs and space, and shows the error

#### Scenario: The session's space

- **WHEN** the page is opened again in the same session
- **THEN** it marks the space the session holds and lists its runs

#### Scenario: The session of mnemo's console

- **WHEN** `/api/session` answers `csrf`, `digest`, `poll_interval`, `space` and `spaces`, as
  mnemo's `console-spaces/session.json` fixture does
- **THEN** the page lists both spaces, marks the selected one, and polls at `poll_interval` seconds

### Requirement: The workflows and runs show status and token use

The page SHALL group `/api/runs` by each run's `workflow`, with the runs newest first and the
workflows ordered by their newest run. Each run SHALL show its `status`, `started`, `ended`,
`step_runs`, `waiting`, and `tokens.card` and `tokens.prompt`. The page SHALL refresh the list at
the interval `/api/session.poll` names while it is open, and a run that changes status SHALL show
its new status within two intervals. A space with no run SHALL say so; the page MUST NOT show a run
the answer did not hold. A run with no recorded token SHALL show `0` for each total. A run whose
answer has no `tokens` object, or a `tokens` object without `card` or `prompt`, SHALL be shown with
`—` for each missing total, and SHALL NOT fail the list. The page SHALL decode `/api/runs` run by
run: a run that does not decode SHALL be left out, the other runs SHALL be shown, and a notice
SHALL say how many runs were left out and give the first decode error. The answer SHALL fail as a
whole only when `runs` is missing or is not a list.

#### Scenario: Two workflows

- **WHEN** the runs hold two workflows with one run each
- **THEN** the page shows two groups, each with its run's status, times, counts and token totals

#### Scenario: A run in progress

- **WHEN** a run's status changes from `running` to `passed` while the page is open
- **THEN** the group shows `passed` within two poll intervals

#### Scenario: An empty space

- **WHEN** the selected space has no run
- **THEN** the page says the space has no run and shows no group

#### Scenario: No token recorded

- **WHEN** a run's step runs recorded no card or prompt token
- **THEN** the run shows `0` card and `0` prompt tokens

#### Scenario: A console without token totals

- **WHEN** `/api/runs` answers runs with `key`, `workflow`, `status`, `started`, `ended`,
  `step_runs`, `waiting` and `stopped_by`, and no `tokens`
- **THEN** the page shows every run with its status, times and counts, and `—` for the card and
  prompt totals, and shows no decode notice

#### Scenario: One malformed run

- **WHEN** `/api/runs` answers three runs and the second has no `status`
- **THEN** the page shows the first and the third run, and a notice says that one run was left out
  and names the missing `status` field

#### Scenario: Not a run list

- **WHEN** `/api/runs` answers an object without `runs`
- **THEN** the read fails, the notice names `/api/runs` and offers a retry, and the runs shown
  before stay

### Requirement: The graph of a run is drawn read-only from its route

Selecting a run SHALL fetch `/api/runs/<run>/graph` once for that run and `/api/runs/<run>` on
every poll. The page SHALL draw a directed graph in SVG: one node per `nodes` entry, placed by its
`layer` and its order in `nodes`; one line per `edges` entry; an `implied` edge lighter or dashed;
a node's fill and label from the status the run's board holds for the step, with a text label so
status is not colour alone; a legend. A node whose step has a step run SHALL be clickable and SHALL
open the node inspector of `mnemo-node-inspector` for that step run, read from
`/api/step-runs/<step-run>`; a node without one SHALL not be clickable. The graph MUST NOT be a
canvas, MUST NOT write, and MUST keep the graph when only a step's status changes. A run whose
graph route answers `404` or an error SHALL show that error in place of the graph. The `run` of
`/api/runs/<run>` SHALL decode with the same rules as a run of `/api/runs`: a `run` without
`tokens`, or with `tokens` lacking `card` or `prompt`, SHALL decode, the graph SHALL be drawn, and
each missing total SHALL be shown as `—`.

#### Scenario: A branch and a join

- **WHEN** the graph holds `a` on layer 0, `b` and `c` on layer 1 and `d` on layer 2, with the
  edges `a→b`, `a→c`, `b→d`, `c→d`
- **THEN** the page draws four nodes in three layers and four lines

#### Scenario: An implied edge

- **WHEN** an edge is marked `implied`
- **THEN** the page draws it dashed or lighter than a declared edge, and the legend says so

#### Scenario: A step's status

- **WHEN** the run's board shows a step `passed` and another `failed`
- **THEN** their nodes carry the two statuses' colours and text labels

#### Scenario: A node's step run

- **WHEN** a node's step has a step run and the person clicks the node
- **THEN** the node inspector opens with that step run's status, attempt, card and prompt tokens,
  the run's progress and the step run's trace

#### Scenario: A fan-out step

- **WHEN** a node is marked as a fan-out
- **THEN** the graph keeps one node for the step and shows that it fans out

#### Scenario: A run detail without token totals

- **WHEN** `/api/runs/<run>` answers a `run` with `key`, `workflow`, `status`, `started`, `ended`,
  `step_runs`, `waiting` and `stopped_by`, and no `tokens`
- **THEN** the page draws the run's graph with the statuses of its board, shows `—` for the card
  and prompt totals, and shows no decode notice

### Requirement: The page stays usable when the API fails

When a read fails, the page SHALL keep the last data it showed, SHALL show a stale or error notice
naming the route, and SHALL offer a retry. A `401` SHALL show the session-expired message. The page
MUST NOT write anything except the space selection, the writes of the `mnemo-decisions` capability,
the writes of the `mnemo-space-workflow` capability, the writes of the `mnemo-new-proposal`
capability (the start of a run through `POST /api/runs`, and the answer or approval of a question or
gate, each through the console's own write route), the Start, the Stop and the Beat now of an
orchestrator, and the controls of a run (`POST /api/runs/<run>/pause`, `/rerun`, `/resume` and
`/cancel`), sent from the run header of `mnemo-run-controls` or from the rail of `mnemo-node-view`;
it MUST NOT carry a credential, a password or a model endpoint, and MUST NOT turn a failure into an
empty space or an empty run list. A notice SHALL say that earlier data is kept only when the page
holds earlier data; on a first read that fails, the notice SHALL say that no run could be loaded.

#### Scenario: The API is unreachable

- **WHEN** a poll of `/api/runs` fails
- **THEN** the last groups stay, a notice names `/api/runs`, and a retry is offered

#### Scenario: The session expires

- **WHEN** a read answers `401`
- **THEN** the page says the session expired and keeps the last data behind the message

#### Scenario: A start or an answer is refused

- **WHEN** a start of a run answers `403`, `404` or `409`, or an answer of the thread answers `409`
  or `422`
- **THEN** the panel keeps what the person typed, shows the console's message, and offers no second
  write

#### Scenario: A write of an orchestrator is refused

- **WHEN** a Start, a Stop or a Beat now of an orchestrator answers `401`, `403` or `409`
- **THEN** the page keeps the last state and shows the console's decision

#### Scenario: A control of a run is refused

- **WHEN** a control of a run answers `400`, `401`, `403` or `409`
- **THEN** the page keeps the run and its graph as they were and shows the console's decision

#### Scenario: The first read fails

- **WHEN** the first read of `/api/runs` fails and no run was shown before
- **THEN** the notice names `/api/runs`, says no run could be loaded, offers a retry, and does not
  say that earlier runs stay below

### Requirement: The page follows the design system and is tested

The page SHALL use the token stylesheet and the components of `Studio.DesignSystem`; no colour
literal SHALL appear outside `Studio.DesignSystem.Tokens.elm`. The spaces panel and the run rows
SHALL be reachable and operable by keyboard, with a visible focus and a text alternative to every
status colour. The suite SHALL test the decoders of `/api/session`, `/api/runs`,
`/api/runs/<run>`, `/api/runs/<run>/graph` and `/api/step-runs/<step-run>` against the fixtures of
the API changes, the grouping and ordering, the token formatting, the graph's pure layout (layers,
x/y, edges, implied) and each state (loading, empty, stale, session expired). `elm-review` and the
CI build of the new entry SHALL pass.

#### Scenario: A colour literal

- **WHEN** a module of `src/Mnemo/` holds a colour literal
- **THEN** the token lint fails

#### Scenario: A changed shape

- **WHEN** a fixture's field is renamed and the decoder is not changed
- **THEN** the decoder test fails

#### Scenario: Keyboard

- **WHEN** the page is driven by keyboard only
- **THEN** a space and a run can be selected, and a node's step run can be opened

### Requirement: The run list is compact and filterable

Each run row SHALL show the run's short id (the last `|`-separated segment of `key`), with the full
`key` as a tooltip and in a copy action. It SHALL show the start time relative to now (for example
`12 min ago`) with the absolute UTC time as a tooltip, and the duration from `started` to `ended`,
or the time elapsed since `started` for a run without `ended`. The page SHALL offer a status filter
with the choices all, running, waiting, queued, failed and passed, each with the number of runs it
would show. `queued` SHALL show the runs stopped by `queued` (status `stopped` with `stopped_by`
`queued`, or a status `queued`), and their status badge SHALL read `queued` with the warning tone. The filter SHALL hide only rows and never change what is fetched. Each workflow header SHALL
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

#### Scenario: Filter on queued

- **WHEN** the space holds one run with status `stopped` and `stopped_by` `queued`, and three other
  runs
- **THEN** the filter shows `queued (1)`, picking it shows only that run with a `queued` badge, `all`
  still counts four, and the polling is unchanged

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
polled again, when the node inspector opens or closes, and reset when another run is selected. The
node inspector SHALL be shown in a side panel next to the graph on a wide screen, and below the
graph on a narrow screen; with no inspector open, the graph SHALL take the full width of the detail area, which takes the page while a run is selected (the spaces and runs columns are hidden until the run is closed). The viewport SHALL be as tall as the fitted graph needs, at most 70% of the window height, and a long chain SHALL wrap into bands so that Fit stays readable, as `mnemo-node-inspector` specifies. The graph
view SHALL offer a control that closes the run, as `mnemo-node-inspector` specifies. The legend
SHALL list every status the graph can show and the implied-edge style.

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
- **THEN** the node inspector shows in a panel to the right of the graph

#### Scenario: No inspector

- **WHEN** a run is selected and no node is open
- **THEN** the graph takes the full width of the graph view

### Requirement: A gate of the run thread shows what is approved

An approval gate of the run thread SHALL draw, before its Approve control, a read-only summary
naming the run with its workflow and status, the exact step run, the gated step and its state,
what the gate asks, how many steps of the run passed, the steps that block it, the recent step runs
of the other steps newest first, and the change of the run's loaded proposal. What the run payload
does not carry (the step title, the pull requests) and what is not loaded SHALL read "not
available". The Approve control MUST NOT be drawn without the summary.

#### Scenario: An approval gate

- **WHEN** the thread holds the approval `steprun|poc|waiting-1/gate/-/1` asking "Sign the report."
- **THEN** a summary names that step run, the question and the gate's state, and it is the first
  element of the controls, before "Approve"

### Requirement: The Spaces panel lists every space of the memory graph

With a session, the page SHALL read `GET /api/spaces` and list the served spaces first, each
selectable as before, with its counts (runs, waiting, failed, deliveries, last activity), then,
under "Not served by this console", every other space with its counts and the console's hint to add
it to `console.spaces`, with no control. A space the session serves SHALL stay selectable whatever
the list says. Counts the console does not give SHALL read "counts not available". A console that
answers `404` SHALL leave the panel as before, served spaces only and no counts; a failed read SHALL
keep the served spaces and say the list is not available. Listing MUST NOT select, create or
delete a space; selecting a served space keeps `POST /api/session/space`.

#### Scenario: A space that is not served

- **WHEN** the list holds `console` and `graphos-studio`, served, and `homelab`, not served
- **THEN** `console` and `graphos-studio` are buttons with their counts, and `homelab` is listed
  with its counts and the `console.spaces` hint and no button

#### Scenario: A console without the route

- **WHEN** `GET /api/spaces` answers `404`
- **THEN** the panel shows the served spaces as buttons and no counts

#### Scenario: A failed read

- **WHEN** `GET /api/spaces` fails
- **THEN** the served spaces stay selectable and the panel says the list of every space is not
  available

