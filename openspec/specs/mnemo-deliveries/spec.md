# mnemo-deliveries Specification

## Purpose
TBD - created by archiving change mnemo-deliveries. Update Purpose after archive.

## Requirements

### Requirement: The page lists the deliveries of the space

The Mnemo page SHALL show a Deliveries view read from `GET /api/deliveries` for the selected space:
one row per delivery with its issue, Linear state, current step (or "done"), done of total, pull
requests and blockers, and for each declared approval whether it is given and by whom. A space with
no delivery SHALL say so. A console that answers `404` SHALL hide the view and say that it does not
serve deliveries.

#### Scenario: Two deliveries

- **WHEN** the console answers two deliveries, one with `w3` given by `ana`
- **THEN** both rows show, and the first says `w3` given by `ana`

#### Scenario: A console without the routes

- **WHEN** `GET /api/deliveries` answers `404`
- **THEN** the view is hidden with a line saying the console does not serve deliveries

### Requirement: The page shows the board of one delivery

Selecting a delivery SHALL read `GET /api/deliveries/<issue>` and show its steps and gates in order
with their state, the current one marked by text and not by colour alone, its blockers, its
approvals with the step each gates and who gave it and when, or that it waits, and its last events.

#### Scenario: An approval given earlier

- **WHEN** the board says `w3` gating `wt` was given by `Jeremie` at 10:07 and `lc` is current
- **THEN** the page shows `w3` given by `Jeremie` at 10:07 and `lc` as the current step

### Requirement: A person approves from the page

An approval that the delivery has reached and that is not given SHALL offer an Approve control
with a name field. Approving SHALL post `{"by"}` with the session's `X-CSRF-Token` to
`POST /api/deliveries/<issue>/approvals/<approval>`, SHALL disable the control while it is sent, and
SHALL show what the console answered: the new board on `200`; on `409` who gave it and when; on
`404` the declared approvals; on `401` the session-expired message. No approval SHALL be shown as
given before the console says so, and no control SHALL be offered for an approval already given or
not reached.

#### Scenario: Approve

- **WHEN** a person types `ana` and approves `w3`, and the console answers `200`
- **THEN** the board shows `w3` given by `ana`, and the control is gone

#### Scenario: Someone was first

- **WHEN** the console answers `409` naming `Jeremie`
- **THEN** the page shows that `Jeremie` gave it and when, and offers no second approval

#### Scenario: Not reached

- **WHEN** the delivery is at a step before the one `w3` gates
- **THEN** `w3` shows as waiting with no Approve control
