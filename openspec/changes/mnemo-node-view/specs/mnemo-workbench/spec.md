## MODIFIED Requirements

### Requirement: The graph of a run is drawn read-only from its route

Selecting a run SHALL fetch `/api/runs/<run>/graph` once for that run and `/api/runs/<run>` on
every poll. The page SHALL draw a directed graph in SVG: one node per `nodes` entry, placed by its
`layer` and its order in `nodes`; one line per `edges` entry; an `implied` edge lighter or dashed;
a node's fill and label from the status the run's board holds for the step, with a text label so
status is not colour alone; a legend. Every node SHALL be selectable, by pointer and by keyboard,
and selecting it SHALL open the node view of the `mnemo-node-view` capability; the step run of a
node that has one SHALL be read from `/api/step-runs/<step-run>`, and a node without one SHALL
request none. The drawing of the graph MUST NOT be a canvas and MUST NOT write (the actions of a
node belong to its view), and MUST keep the graph when only a step's status changes. A run whose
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
- **THEN** the node view opens and shows that step run's status, attempt and card and prompt tokens

#### Scenario: A node without a step run

- **WHEN** a node's step has no step run and the person clicks the node
- **THEN** the node view opens, says the step has not run, and no step run is requested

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
