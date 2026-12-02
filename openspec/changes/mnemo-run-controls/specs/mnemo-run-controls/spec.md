## ADDED Requirements

### Requirement: The node panel shows what the step run did

When a node's step run is shown, the panel SHALL show, besides its status, attempt and token use,
its `output` (as formatted JSON), its `reason` when it failed, and its `log` from
`/api/step-runs/<step-run>`: standard output and standard error under their own headings, each
marked when `truncated` says it was cut, in a scrollable monospace block. A step run with `log`
null and `log_pruned` true SHALL say that its log was pruned; with `log` null and no `log_pruned`,
that it has no log. The panel MUST NOT run anything the log holds and MUST render it as text.

#### Scenario: A failed delegate's log

- **WHEN** a person clicks a failed node whose step run has a log with a cut standard output and an
  error line
- **THEN** the panel shows the reason, the standard output marked as cut, and the error line

#### Scenario: A pruned log

- **WHEN** the step run's log was pruned
- **THEN** the panel says the log was pruned and shows the output and reason

#### Scenario: Markup in a log

- **WHEN** a log holds `<script>` text
- **THEN** the panel shows the text and runs nothing

### Requirement: A finished node can be rerun from the page

A node whose latest step run is `passed` or `failed`, in a run that is not `cancelled`, SHALL offer
*Rerun from here*. Choosing it SHALL first show the steps the rerun reopens (the node and every node
that depends on it in the graph) and ask for confirmation; confirming SHALL post `{"by", "step"}`
to `POST /api/runs/<run>/rerun`. A node that is running, waiting or never run, or in a cancelled
run, MUST NOT offer it.

#### Scenario: Rerun a passed node

- **WHEN** a person chooses *Rerun from here* on passed node `b` of `a → b → c`, `a → d`, and confirms
- **THEN** the page listed `b` and `c` before the confirmation, and posts the rerun of `b`

#### Scenario: A running node

- **WHEN** a node is running
- **THEN** its panel offers no rerun

### Requirement: The run shows its process

For a run that is not final, the run header and the run's row in the run list SHALL show what its
`process` says: with `held` true and a record, *held by pid <pid> on <host> since <since>
(<what>)*, with `since` in the page's local time and its age; with `held` true and no record, *held
by a process that has not written its record*; with `held` false and status `abandoned`, that no
process holds the run. A finished run, which has no `process`, SHALL show none. A run whose answer
has no `process` field (a console older than `run-process-holder`) SHALL show its status as before
and no process line. The page MUST NOT treat the pid as a link or an action.

#### Scenario: A run held by a process

- **WHEN** a run is `running` with `process` `{"held": true, "pid": 4242, "host": "desk", "since":
  "<time>", "what": "resume"}`
- **THEN** its header shows *held by pid 4242 on desk since <local time> (resume)*

#### Scenario: An abandoned run

- **WHEN** a run is `abandoned` with `process` `{"held": false}`
- **THEN** its header and row say that no process holds it, and the header offers *Resume* and *Stop*

#### Scenario: A console without process

- **WHEN** `/api/runs` answers runs without `process`
- **THEN** each run shows its status and no process line

### Requirement: The run offers the controls its status allows

The run header SHALL offer *Pause* for a `running` run, *Resume* for a `stopped` run (any
`stopped_by`), *Rerun last failure* when the run has a failed step run and is not `cancelled`, and
*Stop* for a run that is not `passed`, `failed` or `cancelled`; an `abandoned` run offers *Resume* and *Stop*. *Stop* SHALL ask for confirmation and
a reason and post `/api/runs/<run>/cancel`; *Pause* posts `/pause`, *Resume* `/resume`, *Rerun last
failure* `/rerun` with `last_failed: true`. A control the status does not allow MUST NOT be shown.

#### Scenario: A working run

- **WHEN** a run is `running`
- **THEN** the header offers *Pause* and *Stop*, and not *Resume*

#### Scenario: A paused run

- **WHEN** a run is `stopped` by `paused`
- **THEN** the header offers *Resume* and *Stop*

#### Scenario: A failed run

- **WHEN** a run is `failed`
- **THEN** the header offers *Rerun last failure* and neither *Pause* nor *Stop*

### Requirement: A control shows what the console recorded

Every control SHALL post with the session's `X-CSRF-Token`, a JSON body with `by` (the name the
person gave once in the session, kept only in the page's memory), and no credential. Until the
console answers, the control SHALL show that it was sent and SHALL NOT be sent twice. On `200` the
page SHALL show the run the console returned (status, `stopped_by`, and the launch's `pid` when
there is one) and refresh the run and its graph. On `409` it SHALL show the console's reason and
keep the last state; on `401`, the session-expired message; on `403` or `400`, the console's
decision. The page MUST NOT show a control as done before the console's answer.

#### Scenario: A rerun the console launches

- **WHEN** a rerun answers `200` with the run `stopped` by `rerun` and a launch pid
- **THEN** the page shows the run as the console returned it with the pid, then the next poll shows
  the run `running`

#### Scenario: A refused control

- **WHEN** a pause answers `409` because the run already finished
- **THEN** the page shows the console's reason and keeps the run as it was

### Requirement: The controls are tested against mnemo's fixtures

The decoders of the step-run log, of the four control answers and of their refusals SHALL be tested
against copies of `poc-graphos` `mnemo/test/fixtures/console-api/` files, byte for byte, named after
their source; the provisional rerun fixtures SHALL be removed, and the run rerun of
`mnemo-space-workflow` SHALL post `/api/runs/<run>/rerun`.

#### Scenario: A fixture from mnemo

- **WHEN** the suite runs
- **THEN** each control decoder decodes its copied mnemo fixture, and no provisional rerun fixture
  remains
