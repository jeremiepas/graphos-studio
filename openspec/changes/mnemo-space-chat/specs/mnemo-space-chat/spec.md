## Purpose

A chat drawer per space on the Mnemo page: a person asks a model about the selected space, the model answers
from the console's read-only tools, and anything it proposes is confirmed in the page's existing forms.

## ADDED Requirements

### Requirement: The Mnemo page SHALL offer a chat drawer scoped to the selected space

The Mnemo page SHALL show a Chat button in its header and, when it is pressed, a drawer on every view that
holds the conversation of the selected space, a model picker, and a text box. It SHALL read
`GET /api/chat/models` for the space when the drawer opens and again when the space changes, and SHALL keep the
conversation of each space in memory only. The picker SHALL list every model with its context size, SHALL
select the console's `default` until the person picks, and SHALL mark a model with no tools.

#### Scenario: Open the drawer

- **WHEN** the person presses Chat on a page with a session
- **THEN** the drawer opens titled with the space and the models of that space are read

#### Scenario: A model with no tools

- **WHEN** the person picks a model whose `tools` is false
- **THEN** the picker shows its context size and a "no tools" badge, and its answers carry the badge

#### Scenario: Another space

- **WHEN** the selected space changes while the drawer is open
- **THEN** the models of the new space are read and the conversation of the old one is kept for its return

#### Scenario: No model endpoint

- **WHEN** `GET /api/chat/models` answers `404`
- **THEN** the drawer says "This console has no model endpoint." and shows no text box

### Requirement: A question SHALL be posted with the session's CSRF token and read as a stream

Sending a question SHALL post `{model, messages}` to `POST /api/chat` with the same-origin cookie and the
session's `X-CSRF-Token`, the messages ending with the question and holding only finished earlier answers, the
newest 40 at most, each cut to 20000 characters. The page SHALL read the response as it arrives, through a
script that sends each event to the page as data, and SHALL NOT send while another answer is coming, with an
empty question, without a listed model or without a session. Stop SHALL end the request.

#### Scenario: Events arrive in order

- **WHEN** the console streams `start`, a `tool_call`, its `tool_result`, a `delta`, a `citation`, `usage` and `done`
- **THEN** the answer shows the tool line, the text, the citation and the usage line, and the next question can go

#### Scenario: Refused before the stream

- **WHEN** the console answers `403` or `400` to the post
- **THEN** the answer shows the refusal inline and the turn ends

#### Scenario: The stream is cut

- **WHEN** the body ends or the connection fails before `done`
- **THEN** the answer keeps the text it has and shows that the stream ended before it was complete

### Requirement: The answer SHALL be plain text with its tool calls, citations and errors inline

The answer SHALL render its text as text, never as markup. Each `tool_call` SHALL be a collapsed line with the
tool name, the result's outcome and size, and the arguments inside. Each `citation` SHALL be a link: a `run` or
`step_run` SHALL open in the Runs view of the page, and a `pull_request` SHALL open in a new tab with
`rel="noopener noreferrer"` and only when its address is `http` or `https`. A `usage` event SHALL show the
model, the tokens, the calls and the cost when given. An `error` event SHALL show its code and message inline,
SHALL keep the text received, and SHALL end the turn with no `done`.

#### Scenario: Markup in an answer

- **WHEN** the answer text holds `<script>`
- **THEN** the drawer shows those characters as text and runs nothing

#### Scenario: A pull request citation

- **WHEN** the answer cites a pull request at an `https` address
- **THEN** the link opens a new tab and carries `rel="noopener noreferrer"`

#### Scenario: A budget error

- **WHEN** the console sends `error` with `budget_exceeded` after part of the answer
- **THEN** the drawer shows the part and the error inline

### Requirement: A proposed action SHALL only open the page's own form, filled in

A `proposed_action` event SHALL be shown as the proposal and a button, and pressing it SHALL open an existing
view: `retry` the Runs view on the run, its step and its retry form with the note typed; `approve` To approve;
`start` the Backlog; `resume`, `cancel` and `answer` the run. The chat SHALL NOT send any write, so the
person confirms in that form with their name.

#### Scenario: A proposed retry

- **WHEN** the person presses the button of a `retry` proposal for a run, a step and a note
- **THEN** the run opens on that step with the note in the retry form, and no request to retry is sent

#### Scenario: A proposed approval

- **WHEN** the person presses the button of an `approve` proposal
- **THEN** the To approve view opens and nothing is approved
