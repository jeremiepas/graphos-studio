# mnemo-new-proposal Specification

## Purpose
Let a person start a proposal from a prompt, in the selected space of the Mnemo page, and follow it
as a conversation, answering or approving its questions and gates without leaving the page. The start
and the questions come from the console (`console-start-run` in `poc-graphos`); the answers reuse the
answer and approve forms of `mnemo-decisions` when they are present.
## Requirements
### Requirement: The New proposal panel lists the workflows the console may start

For the selected space, the page SHALL list the workflows the console may start, from
`GET /api/workflows`, in the order the console gives them: each with its `workflow`, its
`description` (null when none), its declared `params`, its `available` flag and, when it is not
available, the `reason`. The page SHALL let the person pick one, and SHALL show, before a person can
start it, the reason a workflow is not available so the page says what the console would refuse. The
page SHALL refresh the list at the session's poll interval, and a `401` SHALL show the
session-expired message.

#### Scenario: Two workflows, one available

- **WHEN** `GET /api/workflows` returns `mnemo-plan` available with `params` `change` and `topic`,
  then `openspec-release` not available with the reason that it is not imported in the space
- **THEN** the panel lists both, `mnemo-plan` with its two fields and `openspec-release` with the
  reason and no field to start it from

#### Scenario: Another space

- **WHEN** the person selects another space
- **THEN** the panel lists the startable workflows of that space, with their params, and none of the
  first

#### Scenario: Nothing is startable

- **WHEN** the session's space holds no `console.startable` entry
- **THEN** the panel says that no workflow can be started from here and shows no picker

### Requirement: The picker fills the chosen workflow with the prompt

When a person picks a workflow, the page SHALL draw one field per declared `param` of that workflow,
with the name of each and a mark when it is required. It SHALL fill the `change` parameter with a
kebab-case name suggested from the prompt, the `idea` parameter with the prompt for a workflow that
asks for an `idea` (`openspec-release`), and the `topic` parameter with the prompt for a workflow that
asks for a `topic` (`mnemo-plan`). A parameter of another name SHALL be left empty for the person to
fill. The page SHALL let the person edit the suggested name and every field before starting.

#### Scenario: mnemo-plan with a change and a topic

- **WHEN** the person picks `mnemo-plan` and types the prompt "rename the poll field"
- **THEN** the panel draws the `change` field filled with the suggested `rename-the-poll-field` and
  the `topic` field filled with the prompt

#### Scenario: openspec-release with an idea

- **WHEN** the person picks `openspec-release` and types the prompt "add a decisions view"
- **THEN** the panel draws the `change` field filled with the suggested `add-a-decisions-view` and
  the `idea` field filled with the prompt

#### Scenario: An extra parameter

- **WHEN** a workflow declares a `param` that is neither `change`, `idea` nor `topic`
- **THEN** the panel draws an empty field for it and the start is refused until the person fills it

### Requirement: A kebab-case change name is suggested from the prompt

The page SHALL suggest, from the prompt, a kebab-case name: lower-case letters, digits and single
hyphens between words, no leading or trailing hyphen and no repeated hyphen. A suggestion that would
not be a valid change name SHALL be corrected to the nearest valid one, or the page SHALL let the
person write a name of their own. The name is sent as the `change` parameter, and is editable before
the start is posted.

#### Scenario: A suggestion from words

- **WHEN** the prompt is "Add a decisions view and follow it"
- **THEN** the suggested `change` is `add-a-decisions-view-and-follow-it`

#### Scenario: A correction

- **WHEN** the prompt is "fix!! the thing"
- **THEN** the suggestion has no exclamation, no capital and no double hyphen

#### Scenario: A written name

- **WHEN** the person replaces the suggestion with `plan-twice`
- **THEN** the start is posted with `change` equal to `plan-twice`

### Requirement: The page starts the run and shows the answer

The page SHALL post `POST /api/runs` with the session's `X-CSRF-Token` and a JSON body
`{"workflow": text, "params": {name: text}, "by": text}` with no other key, the `by` being the
person's name. It SHALL show the run as starting only after the console answered `202`, with the run
object of `GET /api/runs/<run>` and its `launch` (`pid`, `log`). On `403` it SHALL show the message
of a missing or invalid write header; on `400` the malformed body, the extra key, the non-text value
or the parameter problem; on `404` the message of a workflow that is not startable or not imported; on
`409` the message of a live run with the same parameters and its key; on `503` the launch failure and
the stored run, still `queued`. While sending, the start control SHALL be disabled, so one click sends
one write. A decided run goes to the conversation thread.

#### Scenario: A start accepted

- **WHEN** the page posts a start of `mnemo-plan` with the CSRF header and the console answers `202`
- **THEN** the panel shows the run `stopped` by `queued` and its launch, and the thread opens on it

#### Scenario: No write header

- **WHEN** the body is posted without the CSRF header
- **THEN** the answer is `403`, the panel is unchanged and nothing is launched

#### Scenario: The same proposal twice

- **WHEN** the same start is posted again while the first run is not final
- **THEN** the answer is `409` with the first run's key, and the panel shows it

#### Scenario: A workflow that is not startable

- **WHEN** a workflow has no `console.startable` entry and the page posts a start of it
- **THEN** the answer is `404` saying it is not startable, and nothing is launched

#### Scenario: A launch that fails

- **WHEN** the run is stored and the launcher cannot start a process
- **THEN** the answer is `503` with the stored run, still `queued`, and the panel shows it

### Requirement: The view follows the design system and is tested

The view SHALL use the token stylesheet and the components of `Studio.DesignSystem`; no colour literal
SHALL appear outside `Studio.DesignSystem.Tokens.elm`. Every field, control and step SHALL be
reachable and operable by keyboard, with a visible focus and a label. The suite SHALL test the
decoders of `GET /api/workflows` and `POST /api/runs` against fixtures copied byte for byte from
`poc-graphos` origin/main `mnemo/test/fixtures/console-api` once `console-start-run` is merged; the
form built from an answer schema and the answer it builds; the start and each of its outcomes; and
each step and gate of a thread. `elm-review` and the CI build of the Mnemo entry SHALL pass.

#### Scenario: A changed shape

- **WHEN** a field of the `workflows.json` fixture is renamed and the decoder is not changed
- **THEN** the decoder test fails

#### Scenario: Keyboard

- **WHEN** the panel is driven by keyboard only
- **THEN** a workflow is picked, a field filled, the start posted and an answer sent

#### Scenario: A colour literal

- **WHEN** a module of the view holds a colour literal
- **THEN** the token lint fails

