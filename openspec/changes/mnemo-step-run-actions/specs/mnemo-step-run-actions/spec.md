## Purpose

Let a person follow and act on one step run and one failed run from the run graph of the Mnemo
page: read the model's output, open the step's trace, rerun a step, and put a failed run back to
work, through the console's existing routes.

## ADDED Requirements

### Requirement: The step run panel shows the output

When a node's step run is shown, the panel SHALL show the step run's `output` read from
`/api/step-runs/<step-run>`: a JSON string as its text, any other JSON value pretty-printed with an
indentation of two spaces. The output SHALL be shown read-only in a block of bounded height that
scrolls, so a large output never widens or lengthens the page, with a copy action for the whole
text. A `null` or missing `output` SHALL be shown as the sentence that the step run recorded no
output.

#### Scenario: A JSON object output

- **WHEN** the step-run answer holds `"output": {"number": 18, "url": "https://x/pull/18"}`
- **THEN** the panel shows the object pretty-printed in the output block and a copy action

#### Scenario: No output

- **WHEN** the step-run answer holds `"output": null`
- **THEN** the panel says that the step run recorded no output

### Requirement: The step run panel links to the trace

When the step-run answer holds `page`, the panel SHALL show a **Trace** link to that path, opened
in a new tab with `target="_blank"` and `rel="noopener noreferrer"`, so the Mnemo page stays where it
was; beside it the panel SHALL say what the answer's `trace` holds: its mode, its number of model
calls, and whether content was recorded or why it is not available. When the answer holds no `page`
(an older console), the panel SHALL say that the trace is not available and SHALL show no link.
When `trace` is `null`, the panel SHALL keep the link to the page and say that no trace was
recorded. The link SHALL be reachable with the keyboard.

#### Scenario: A content trace

- **WHEN** the answer holds `page` `/step-runs/steprun%7Cpoc%7Cr1%2Fa%2F-%2F1` and `trace` with mode
  `content` and two model calls
- **THEN** the panel shows a Trace link to that path with `target="_blank"` and
  `rel="noopener noreferrer"`, and says `content · 2 model calls`

#### Scenario: An older console

- **WHEN** the answer holds neither `page` nor `trace`
- **THEN** the panel says that the trace is not available and holds no link

### Requirement: A finished step can be rerun from its panel

The panel of a step whose status on the run's board is `failed` or `passed` SHALL offer **Rerun
step**, which
SHALL post `POST /api/runs/<run>/rerun` with the session's `X-CSRF-Token` and the JSON body
`{"by": <name>, "step": <step id>}`, plus `"note"` when the person typed one. A step that is
`pending` (a step a rerun reopened included, whatever its older step run says), `skipped`,
`running` or `waiting` SHALL offer no rerun. For a run that is `cancelled`, or
that a process holds (`process.held`, or status `running`), the control SHALL be disabled with the
reason.

#### Scenario: Rerun a failed step

- **WHEN** the person named `ana` opens the failed step `b` of the run `run|poc|r1` and presses
  Rerun step
- **THEN** the page posts `/api/runs/run%7Cpoc%7Cr1/rerun` with `{"by": "ana", "step": "b"}`

#### Scenario: A step that waits for a person

- **WHEN** the open step run is `waiting`
- **THEN** the panel offers no Rerun step

#### Scenario: A cancelled run

- **WHEN** the run is `cancelled` and its failed step is open
- **THEN** Rerun step is disabled and says that a cancelled run cannot be rerun

### Requirement: A failed run can be put back to work

The header of a selected run whose status is `failed` SHALL offer **Put back in queue**, which SHALL
post `POST /api/runs/<run>/rerun` with the session's `X-CSRF-Token` and `{"by": <name>,
"last_failed": true}`, plus `"note"` when typed. The page SHALL state next to the control that the
console reopens the last failed step and the steps after it and launches the run at once, rather
than leaving it queued. A run that is `passed`, `cancelled` or not failed SHALL offer no such
control.

#### Scenario: Requeue a failed run

- **WHEN** the person named `ana` selects the failed run `run|poc|r2` and presses Put back in queue
- **THEN** the page posts `/api/runs/run%7Cpoc%7Cr2/rerun` with `{"by": "ana", "last_failed":
  true}` and says that the run is launched at once

#### Scenario: A passed run

- **WHEN** the selected run is `passed`
- **THEN** its header offers no Put back in queue

### Requirement: A rerun write is named, single and confirmed by the console

Both reruns SHALL require the person's name: with an empty name the control SHALL be disabled and
the page SHALL say that a name is needed, and no request SHALL be sent. While a rerun is in flight
its control SHALL be disabled, so one press sends one request. On `200` the page SHALL say what the
console answered (the run's status and the launch's pid and log when it names a launch) and SHALL
put the run and the steps of the answer in place of the stored ones, so a control the answered run
no longer allows cannot be pressed again, and SHALL read `/api/runs/<run>`, `/api/runs/<run>/graph`,
`/api/runs` and the open step run again; it MUST NOT change a status before the console answered.
Selecting another run SHALL drop the note and the answer of the last one. A `404` refusal SHALL also
say that the console writes only the space it was started with. On a refusal (`400`, `403`, `404`, `409`, `503`)
the page SHALL show the console's `error` inline beside the control, SHALL keep the selected run and
step run, and SHALL re-enable the control. A `401` SHALL be handled as every other expired session.

#### Scenario: A refusal

- **WHEN** the console answers `409` with `{"error": "the run r1 is being run by another process"}`
- **THEN** the panel shows that reason beside the control, the selection is unchanged and the control
  can be pressed again

#### Scenario: A success

- **WHEN** the console answers `200` with the run stopped by `rerun` and `launch` `{pid 4242, log
  /state/mnemo/orchestrator/poc/w-ctl.log}`
- **THEN** the page shows the status, the pid and the log, and reads the run, its graph, the run list
  and the step run again

#### Scenario: A second press after the answer

- **WHEN** the console answered `200` to Put back in queue with the run stopped by `rerun`
- **THEN** the run header no longer offers Put back in queue before the next read, and a press sends
  nothing

#### Scenario: No name

- **WHEN** the name is empty
- **THEN** both controls are disabled, the page says a name is needed, and nothing is sent
