## ADDED Requirements

### Requirement: The Mnemo page SHALL offer a Backlog view of the workflows never started

The Mnemo page SHALL offer a *Backlog* entry beside *Runs*, *Deliveries*, *To approve* and *Configuration*, and its label SHALL carry `counts.never_started` as soon as `GET /api/workflows/backlog` answered, whichever view is open and whichever filter is chosen. The view SHALL list the workflows of the answer under three filters: never started (the default), never started plus those whose runs were all cancelled, and all. It SHALL order them unblocked first and then by the oldest `created`, a workflow without a `created` after the dated ones. A console that answers `404` MUST be shown as not offering the backlog yet, and the view MUST NOT write anything while it only reads.

#### Scenario: The count in the nav

- **WHEN** the console answers `counts.never_started` 3 while the Runs view is open
- **THEN** the nav entry reads `Backlog (3)`

#### Scenario: The default filter

- **WHEN** the answer holds five workflows, three of them with no run and one with only a cancelled run
- **THEN** the view lists the three never started and not the cancelled one

#### Scenario: The all-cancelled toggle

- **WHEN** the person chooses *Also all cancelled*
- **THEN** the workflow whose runs were all cancelled is listed with the three never started, and the nav count stays 3

#### Scenario: Unblocked first, then oldest

- **WHEN** a blocked workflow is older than two unblocked ones
- **THEN** the two unblocked ones are listed first, the older of them first, and the blocked one last

#### Scenario: A console without the route

- **WHEN** `GET /api/workflows/backlog` answers `404`
- **THEN** the view says the console does not offer the backlog yet and offers a retry

### Requirement: A backlog row SHALL show where the workflow comes from, what ran of it and what blocks it

Each row SHALL show the workflow name, its description, its `change` and `source.path` and `created` when the console found them, the counts of its runs by status, its last run, its prerequisites with whether each passed, and the workflows that queue it. A fact the console did not find (`null`) MUST be shown as not found, and MUST NOT be hidden or shown as empty. The last run SHALL be a control that opens that run in the Runs view. A row with a prerequisite that has not passed SHALL say `blocked by <workflow> (last run <status>)`, or `(never run)` when it has no run.

#### Scenario: A blocked row

- **WHEN** `hlib-build-d` requires `hlib-build-c`, whose only run was cancelled
- **THEN** its row reads `Blocked by hlib-build-c (last run cancelled)`

#### Scenario: A source not found

- **WHEN** `source` is `null`
- **THEN** the row says `source not found`

#### Scenario: The last run

- **WHEN** the person presses the last run of a row
- **THEN** the Runs view opens on that run

### Requirement: Start and Queue SHALL send POST /api/runs from the row and show the console's answer

Each row SHALL offer *Start* and *Queue*, both sending `POST /api/runs` with the session's `X-CSRF-Token` and a JSON body of `workflow`, `params` (one field per declared parameter, in declared order) and `by` (the shared *Your name* field). *Queue* SHALL add `"queue": true` and nothing else. Both controls MUST be disabled, with the reason, when the console says `available` is false, when a prerequisite has not passed, when the name or a parameter is blank, or while a write of that row is in flight. A `202` SHALL be shown as accepted (started, or queued when `launch` is `null`) with the run, and a `409` or a `400` SHALL be shown with the console's message and, for a `409`, a control that opens the live run. The page MUST NOT show a workflow as started before the console answered, and SHALL read the backlog again after every answer.

#### Scenario: Start

- **WHEN** a person who typed a name presses *Start* on `mnemo-plan`
- **THEN** the page sends `{"workflow":"mnemo-plan","params":{...},"by":"<name>"}` to `POST /api/runs`, without a `queue` key

#### Scenario: Queue

- **WHEN** the person presses *Queue*
- **THEN** the body is the same with `"queue": true`, and a `202` with `launch` null is shown as queued

#### Scenario: Disabled with a reason

- **WHEN** the row is blocked, unavailable, or the name is empty
- **THEN** *Start* and *Queue* are disabled and the row says why

#### Scenario: A refusal

- **WHEN** the console answers `409` naming a live run
- **THEN** the row shows the console's message and a control that opens that run
