## MODIFIED Requirements

### Requirement: The view follows the design system and is tested

The view SHALL use the token stylesheet and the components of `Studio.DesignSystem`, with no colour
literal outside `Studio.DesignSystem.Tokens.elm`. Every row, filter choice, step and control SHALL
be reachable and operable by keyboard, with a visible focus and a label, and every state SHALL have
a text so that status is not colour alone. The suite SHALL test: the decoders of
`GET /api/deliveries`, `GET /api/deliveries/<issue>` and each answer of the approval against
fixtures copied byte for byte from `poc-graphos` `mnemo/test/fixtures/console-api` at the rev the dev
stack pins (`deliveries.json`, `delivery.json`, `delivery-approve.json`, `delivery-approve-given.json`,
`delivery-approve-unknown.json`), with no provisional fixture left for these routes; the rule that says
a delivery waits for a person; the row order and the filter counts; the board of a human step; the
approval's enabled, sending, given and refused states; and the not-served, stale and session-expired
states. `elm-review` and the CI build of the Mnemo entry SHALL pass.

#### Scenario: A changed shape

- **WHEN** a field of a delivery fixture is renamed and the decoder is not changed
- **THEN** the decoder test fails

#### Scenario: Keyboard

- **WHEN** the view is driven by keyboard only
- **THEN** Deliveries can be selected, a delivery opened, and a pending approval given

#### Scenario: The pinned console serves the routes

- **WHEN** the dev stack runs the console at the pinned rev and Deliveries is selected
- **THEN** the list is read from `/api/deliveries` and the view does not say "not served"

#### Scenario: No provisional delivery fixture

- **WHEN** the fixture check of `studio:ci` runs
- **THEN** it lists the five delivery files as copies of merged files and none under `provisional/`
