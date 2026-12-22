# mnemo-heartbeats-view Specification

## Purpose
Show, on the Mnemo page of the Studio, every configured orchestrator and every run process it holds,
across all the spaces the console serves, on one page, with a Start, a Stop and a Beat now for each
and a summary of how many are live.

## Requirements

### Requirement: The view lists every configured orchestrator across all served spaces

The Mnemo page SHALL have a Heartbeats view that lists every orchestrator the console's
`GET /api/orchestrators` gives, one card or row per item (one per served space), with its name or,
when the space has no orchestrator entry (`name` null, `supervised` false), its space as the label;
its space, its directory, whether it is live, the lock holder's pid, host and since (`holder`), its
last heartbeat as a time and an age (`heartbeat.at`), its sequence, what it holds, launches, what is
left to a person, its causes, and, for an entry, its state, restarts, last start, last exit, next
start, who stopped it, and the path of its log. Every nullable field of an item SHALL be read as
absent, never as an error. Each item SHALL be decoded on its own: an item that does not decode SHALL
show a row saying that it could not be read, with the first decode error, and the other items SHALL
still be listed. The page header SHALL show the number live of the number configured, in one line;
a space with neither an entry nor a live orchestrator is not counted. The view SHALL refresh the list and the summary at the interval `/api/session.poll`
names. A dead or a never-started orchestrator SHALL be shown as such; the view MUST NOT hide an
orchestrator because it is not live. A console that does not serve `/api/orchestrators` (`404`)
SHALL say that this console does not serve the orchestrators, and SHALL show no state, no heartbeat
and no summary. The page MUST NOT decide by itself that an orchestrator is live or gone: the age of
the last heartbeat is shown as an age and changes no state.

#### Scenario: A space with no entry

- **WHEN** an item has `name` null, `supervised` false and no `holder`
- **THEN** the view lists it labelled by its space, as never started or dead, with no control

#### Scenario: One item that does not decode

- **WHEN** one item of `orchestrators` lacks a required field
- **THEN** the view shows one "could not be read" row with the first decode error and lists the other
  items

#### Scenario: Several spaces, several orchestrators

- **WHEN** `GET /api/orchestrators` holds one live orchestrator and one dead orchestrator, on two
  different spaces
- **THEN** the view lists both, one on its space, and the header says that one of two is live

#### Scenario: Live

- **WHEN** the console reports an orchestrator that is live and whose last heartbeat is three
  minutes old
- **THEN** the view shows it as live, its last heartbeat as three minutes old, and no stale mark

#### Scenario: Dead or never started

- **WHEN** the console reports an orchestrator that is not live and has no heartbeat
- **THEN** the view shows it as not live with no heartbeat, and never hides it

#### Scenario: The age never changes the state

- **WHEN** a poll brings the same orchestrator whose heartbeat is now an hour old
- **THEN** the view still shows it live, and shows the heartbeat as an hour old, and marks no state

#### Scenario: A console without the route

- **WHEN** `GET /api/orchestrators` answers `404`
- **THEN** the view says the console does not serve the orchestrators, and shows no state, no
  heartbeat and no summary

#### Scenario: A failed poll

- **WHEN** a poll of `GET /api/orchestrators` gets no answer after the view showed state
- **THEN** the last state stays, marked stale with the time it was read, and a retry is offered

#### Scenario: Another space

- **WHEN** the console serves several spaces and the person changes nothing
- **THEN** the view lists the orchestrators of every space, each on its own

#### Scenario: No orchestrator configured

- **WHEN** `GET /api/orchestrators` holds no orchestrator
- **THEN** the view says that no orchestrator is configured and the header shows zero of zero

### Requirement: The held runs are listed as a table

The view SHALL list every run process the console's orchestrators hold now, in a table, each row
with its run, its workflow, its space, its pid, its host, since when it has been held, and what the
orchestrator holds it for. Each row SHALL select its run in the runs view of its space. A run the
orchestrator does not hold SHALL not be listed. The page SHALL refresh the table at the interval
`/api/session.poll` names, and a row that changes SHALL show its new value within two intervals. A
space with no held run SHALL show no row for it.

#### Scenario: Two held runs, two spaces

- **WHEN** the orchestrators hold two run processes on two different spaces
- **THEN** the table lists both, each on its space, with its run, workflow, pid, host and since

#### Scenario: From a row to its run

- **WHEN** the person selects a row of the table
- **THEN** its run is selected in the runs view of its space and its graph is drawn

#### Scenario: No held run

- **WHEN** the console reports no run process held now
- **THEN** the table shows no row

#### Scenario: A failed poll of the held runs

- **WHEN** the poll that brings the held runs gets no answer after a table was shown
- **THEN** the last table stays, marked stale with its time, and a retry is offered

### Requirement: Start, Stop and Beat now are offered by state

Each orchestrator of the view SHALL offer Start, Stop and Beat now, posted to
`POST /api/orchestrators/<name>/start|stop|beat` with the session's `X-CSRF-Token` and `by`. A
control SHALL be shown only when the orchestrator's state allows it (Start for a supervised entry
that is not live; Stop and Beat now for a live one whose `holder.controls` lists it, and for none
when there is no `holder`), only for an item with a `name` (the route addresses an entry by name),
and SHALL be disabled while it
is posted, so one click sends one write. The view SHALL show, for each control, what the console
answered: the record the console holds, a refusal with the console's decision, a failure with no
answer and a session-expired message. The view MUST NOT show an action as done before the console
said so, and MUST NOT offer a control the console does not yet serve. The view SHALL send no
credential and SHALL show the console's origin.

#### Scenario: Start a dead orchestrator

- **WHEN** an orchestrator is not live and the console offers `start`
- **THEN** the view shows a Start control, and after the console answers `200` the orchestrator
  shows as live with what the console recorded

#### Scenario: Stop a live orchestrator

- **WHEN** an orchestrator is live and the console offers `stop`
- **THEN** the view shows a Stop control, and after the console answers `200` the orchestrator
  shows as not live with what the console recorded

#### Scenario: Beat now

- **WHEN** an orchestrator is live and the console offers `beat`
- **THEN** the view shows a Beat now control, and after the console answers `200` the heartbeat is
  refreshed with what the console recorded

#### Scenario: A control the state does not allow

- **WHEN** a dead orchestrator is shown
- **THEN** no Stop control is shown for it, and a Start control is shown only when the console
  offers it

#### Scenario: One click, one write

- **WHEN** a person clicks Start twice before the console answered
- **THEN** one write is posted, and the control is disabled while it is posted

#### Scenario: A control the console does not offer

- **WHEN** the console does not list `stop` for a live orchestrator
- **THEN** no Stop control is shown for it

#### Scenario: A refused write

- **WHEN** the console answers `409` or `422` to a write
- **THEN** the view shows the console's decision and the last state stays

#### Scenario: No answer

- **WHEN** a write gets no answer
- **THEN** the view shows the error, keeps the last state, and offers to try again

#### Scenario: The session expires

- **WHEN** a write answers `401`
- **THEN** the view shows the session-expired message and keeps the last state behind it

### Requirement: The view follows the design system and is tested

The view SHALL use the token stylesheet and the components of `Studio.DesignSystem`, with no colour
literal outside `Studio.DesignSystem.Tokens.elm`. Every orchestrator card, row and control SHALL be
reachable and operable by keyboard, with a visible focus and a label; every state SHALL have a text
so status is not colour alone. The suite SHALL test: the decoders of `GET /api/orchestrators` and of
the answer of each write against fixtures copied from `poc-graphos`
`mnemo/test/fixtures/console-orchestrators` at the rev the dev stack pins, with no provisional fixture
left for these routes; the three cases of an item (supervised, unsupervised live, unsupervised dead);
the summary of how many are
live; the age shown as a time and an age and never changing the state; the held-run table; and each
state of the view (loading, live, dead, never started, not served, stale, session expired).
`elm-review` and the CI build of the Mnemo entry SHALL pass.

#### Scenario: A changed shape

- **WHEN** a field of the fixture is renamed and the decoder is not changed
- **THEN** the decoder test fails

#### Scenario: Keyboard

- **WHEN** the view is driven by keyboard only
- **THEN** an orchestrator can be reached, a control activated and a write sent

#### Scenario: A colour literal

- **WHEN** a module of the view holds a colour literal
- **THEN** the token lint fails
