## ADDED Requirements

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
