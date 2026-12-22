## MODIFIED Requirements

### Requirement: The graph of a run is drawn read-only from its route

Selecting a run SHALL fetch `/api/runs/<run>/graph` once for that run and `/api/runs/<run>` on
every poll. The page SHALL draw a directed graph in SVG: one node per `nodes` entry, placed by its
`layer` and its order in `nodes`; one line per `edges` entry; an `implied` edge lighter or dashed;
a node's fill and label from the status the run's board holds for the step, with a text label so
status is not colour alone; a legend. A node whose step has a step run SHALL be clickable and SHALL
show that step run's status, attempt and token use, read from `/api/step-runs/<step-run>`, with
the output, the trace link and the rerun of `mnemo-step-run-actions`; a node without one SHALL not
be clickable. Clicking or pressing Enter or Space on a node SHALL keep selecting it. The graph MUST NOT be a canvas, MUST NOT write (the rerun of `mnemo-step-run-actions` is a
control beside it), and MUST keep
the graph when only a step's status changes. A run whose graph route answers `404` or an error
SHALL show that error in place of the graph. The `run` of `/api/runs/<run>` SHALL decode with the
same rules as a run of `/api/runs`: a `run` without `tokens`, or with `tokens` lacking `card` or
`prompt`, SHALL decode, the graph SHALL be drawn, and each missing total SHALL be shown as `—`.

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
- **THEN** the page shows that step run's status, attempt and card and prompt tokens

#### Scenario: A fan-out step

- **WHEN** a node is marked as a fan-out
- **THEN** the graph keeps one node for the step and shows that it fans out

#### Scenario: A run detail without token totals

- **WHEN** `/api/runs/<run>` answers a `run` with `key`, `workflow`, `status`, `started`, `ended`,
  `step_runs`, `waiting` and `stopped_by`, and no `tokens`
- **THEN** the page draws the run's graph with the statuses of its board, shows `—` for the card
  and prompt totals, and shows no decode notice

#### Scenario: Keyboard selection of a node

- **WHEN** a node with a step run has the focus and the person presses Enter
- **THEN** the step run panel opens on that step run, as a click does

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
