# mnemo-proposal-summary Specification

## Purpose

Let a person see, in the Mnemo page, the summary of the OpenSpec proposal a run works on, so they
can validate a gate such as `accept-proposal` without opening the proposal's files.

## Requirements

### Requirement: The run view shows the proposal of a run

For a run the console's `GET /api/runs/<run>/proposal` gives a proposal for, the Mnemo page SHALL
show a proposal section. It SHALL show, as the console gives it, the summary sentence, the Why
text, the What Changes as bullets, the list of the new capabilities, the list of the modified
capabilities, the task counts done and open, and the source path of the proposal. The page SHALL
show the texts and the capabilities as the console gave them, adding no interpretation and removing
no part, and SHALL show the source path as a text that can be copied; it MUST NOT try to read a
file at that path. The section SHALL be read once for the selected run, like the graph of that run.

#### Scenario: A run that works on a proposal

- **WHEN** `GET /api/runs/<run>/proposal` gives a proposal with a summary sentence, a Why text,
  three What Changes bullets, two new capabilities, one modified capability, two tasks done and one
  open, and a source path
- **THEN** the run view shows a proposal section with all of them, the source path as a copyable
  text, and no more or less than the answer held

#### Scenario: A proposal with no tasks and one capability

- **WHEN** the proposal holds a summary, a Why text and one What Change, no new capability, one
  modified capability, and no tasks
- **THEN** the section shows those values, and the task counts show zero done and zero open

#### Scenario: A second capability does not hide the first

- **WHEN** the person selects another run that also works on a proposal
- **THEN** the section shows the second proposal and not the first, read once for the second run

### Requirement: The gate shows the proposal of a run that waits on it

When a run waits at an accept-proposal gate, the Mnemo page SHALL show the proposal section of that
run at the gate, with the same contents as in the run view, so a person can validate the proposal
before deciding about the gate. A run that waits at no accept-proposal gate SHALL NOT show the
proposal section at a gate.

#### Scenario: A run that waits at an accept-proposal gate

- **WHEN** a run waits at an accept-proposal gate and its proposal route gives a proposal
- **THEN** the gate shows the proposal section, and a person can read it before approving the run

#### Scenario: A run that waits at another gate

- **WHEN** a run waits at a gate that is not an accept-proposal gate
- **THEN** the gate shows no proposal section

#### Scenario: A run that waits and has no proposal

- **WHEN** a run waits at an accept-proposal gate but its proposal route answers `404`
- **THEN** the gate shows no proposal section for it

### Requirement: A run without a change shows no proposal

A run that works on no proposal SHALL show no proposal section. The console answers `404` for
such a run at `GET /api/runs/<run>/proposal`; the page SHALL show nothing for the proposal and
SHALL NOT show an error for the `404`, and SHALL keep the rest of the run view.

#### Scenario: A run that works on no proposal

- **WHEN** `GET /api/runs/<run>/proposal` answers `404` for the selected run
- **THEN** the run view shows no proposal section and no error, and keeps the rest of the run

#### Scenario: A run without a proposal route served

- **WHEN** a console has no proposal route and the selected run works on no proposal
- **THEN** the run view shows no proposal section, as for a `404`

### Requirement: A missing or unreadable proposal shows the error

The Mnemo page SHALL show an error: when the proposal route answers `401`, or answers otherwise without a proposal the page can decode,
the Mnemo page SHALL show the console's error in place of the proposal section, with the message
the console gave. The page SHALL NOT treat such an error as a `404`, and SHALL NOT show a partial
section built from an answer that does not decode.

#### Scenario: The session expires on the proposal read

- **WHEN** `GET /api/runs/<run>/proposal` answers `401` for a run that the page has no proposal
  for yet
- **THEN** the page shows the session-expired message and no proposal section

#### Scenario: An answer that does not decode

- **WHEN** the proposal route answers with a body that does not hold a proposal the page can decode
- **THEN** the page shows the console's error in place of the section and shows no partial proposal

#### Scenario: An unreadable proposal

- **WHEN** the proposal route answers without the summary sentence of a proposal
- **THEN** the page shows the console's error and shows no section built from the missing field

### Requirement: The view reads the proposal and never changes it

The proposal section SHALL offer no write: it posts no request that is not a `GET` of
`/api/runs/<run>/proposal`, and it carries no credential, password or model endpoint. The page
SHALL refresh the section at the interval `/api/session.poll` names only when the section is open,
and SHALL keep the last proposal it showed when a later read of the same run fails.

#### Scenario: No request but a read

- **WHEN** the proposal section is open and the page is used for a whole session
- **THEN** every request it causes is a `GET` of `/api/runs/<run>/proposal`, and none writes

#### Scenario: A later read of the same run fails

- **WHEN** a proposal was shown for the selected run and a later read of that run's proposal fails
- **THEN** the last proposal stays in the section, marked as needing a retry, and the rest of the
  run view is unchanged

### Requirement: The view follows the design system and is tested

The section SHALL use the token stylesheet and the components of `Studio.DesignSystem`, with no
colour literal outside `Studio.DesignSystem.Tokens.elm`. The summary, the Why, the What Changes,
every capability, the task counts and the source path SHALL be reachable and operable by keyboard,
with a visible focus and a label. The suite SHALL test the decoder of `/api/runs/<run>/proposal`
against a fixture copied byte for byte from `poc-graphos` `origin/main`
`mnemo/test/fixtures/console-api`, and the states of the section: a proposal shown, a `404` that
shows nothing, a missing or unreadable proposal that shows the error, and the read-only rule.
`elm-review` and the CI build of the Mnemo entry SHALL pass.

#### Scenario: A changed shape

- **WHEN** a field of the proposal fixture is renamed and the decoder is not changed
- **THEN** the decoder test fails

#### Scenario: Keyboard

- **WHEN** the section is driven by keyboard only
- **THEN** the summary, the Why, the What Changes, the capabilities, the task counts and the
  source path can each be reached and read

#### Scenario: A colour literal

- **WHEN** a module of the section holds a colour literal
- **THEN** the token lint fails
