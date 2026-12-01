## MODIFIED Requirements

### Requirement: The page stays usable when the API fails

When a read fails, the page SHALL keep the last data it showed, SHALL show a stale or error notice
naming the route, and SHALL offer a retry. A `401` SHALL show the session-expired message. The page
MUST NOT write anything except the space selection, the writes of the `mnemo-decisions` capability,
the writes of the `mnemo-space-workflow` capability, the writes of the `mnemo-new-proposal`
capability (the start of a run through `POST /api/runs`, and the answer or approval of a question or
gate, each through the console's own write route), the Start, the Stop and the Beat now of an
orchestrator, and the approval of a delivery approval of the `mnemo-deliveries-view` capability
through `POST /api/deliveries/<issue>/approvals/<approval>`; it MUST NOT carry a credential, a
password or a model endpoint, and MUST NOT turn a failure into an empty space or an empty run list.
A notice SHALL say that earlier data is kept only when the page holds earlier data; on a first read
that fails, the notice SHALL say that no run could be loaded.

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

#### Scenario: A delivery approval is refused

- **WHEN** the approval of a delivery approval answers `400`, `403`, `404` or `409`
- **THEN** the board keeps the last state, shows the console's message, and offers no second write

#### Scenario: The first read fails

- **WHEN** the first read of `/api/runs` fails and no run was shown before
- **THEN** the notice names `/api/runs`, says no run could be loaded, offers a retry, and does not
  say that earlier runs stay below
