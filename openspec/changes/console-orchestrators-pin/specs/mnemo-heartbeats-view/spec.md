## MODIFIED Requirements

### Requirement: The view follows the design system and is tested

The view SHALL use the token stylesheet and the components of `Studio.DesignSystem`, with no colour
literal outside `Studio.DesignSystem.Tokens.elm`. Every orchestrator card, row and control SHALL be
reachable and operable by keyboard, with a visible focus and a label; every state SHALL have a text
so status is not colour alone. The suite SHALL test: the decoders of `GET /api/orchestrators` and of
the answer of each write against fixtures copied from `poc-graphos` `mnemo/test/fixtures/console-orchestrators`
at the rev the dev stack pins, with no provisional fixture left for these routes; the summary of how many
are live; the age shown as a time and an age and never changing the state; the held-run table; and each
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

#### Scenario: The pinned console serves the route

- **WHEN** the dev stack runs with the pinned console
- **THEN** the Heartbeats view lists the orchestrators and does not say the console does not serve them
