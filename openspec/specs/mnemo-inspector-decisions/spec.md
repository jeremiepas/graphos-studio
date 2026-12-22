# mnemo-inspector-decisions Specification

## Purpose
TBD - created by archiving change mnemo-inspector-decisions. Update Purpose after archive.
## Requirements
### Requirement: The node inspector approves a gate and answers a question

When the open node's step run has a pending decision in the run's inbox, the node inspector SHALL
show a "Decision" section directly under its header, before Status. For an approval gate the section
SHALL show the summary of what is approved, then the name field and an Approve control. For a
question it SHALL show the answer form drawn from the decision's answer schema, then the name field
and an answer control. The controls SHALL post to the console's own write route for that step run
through `Mnemo.Api`, with the session's `X-CSRF-Token`, and SHALL send one write per press. While a
write is in flight the section SHALL say so and the control SHALL be disabled. The page SHALL show
the decision as recorded only after the console answered `200`, with the author and the time it
recorded, and SHALL then re-read the run. On `409` it SHALL show the decision that won and its
author and offer no action again; on `422` the console's message next to the form, keeping the typed
answer; on `401` the session-expired message. A node with no pending decision SHALL show no Decision
section.

#### Scenario: An approval is shown and sent

- **WHEN** the open node waits at an approval gate
- **THEN** the inspector shows the summary of what is approved, then the name field and an Approve
  control, and pressing it sends one approval write

#### Scenario: A question is answered

- **WHEN** the open node asks a question whose answer schema holds `files` as a required string
- **THEN** the inspector shows a labelled `Files *` field and a "Send the answer" control, enabled
  once the name and the field are filled, and sending posts the answer

#### Scenario: The write is shown as recorded only after the console answered

- **WHEN** the approval or the answer is sent and the console has not answered
- **THEN** the section shows it as sending; after a `200` it shows the console recorded it, with the
  author and the time, and the run is read again

#### Scenario: Another decision won

- **WHEN** the console answers `409`
- **THEN** the section shows the decision that won and its author, and no control again

#### Scenario: An answer that does not fit

- **WHEN** the console answers `422`
- **THEN** the section shows the console's message next to the form and keeps the typed answer

#### Scenario: No pending decision

- **WHEN** the open node has no pending decision in the inbox
- **THEN** the inspector shows no Decision section

#### Scenario: Keyboard and labels

- **WHEN** the section is driven by keyboard only
- **THEN** every field has a label, the name field and the controls are reachable in order, and the
  section is a labelled region

