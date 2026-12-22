## MODIFIED Requirements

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
