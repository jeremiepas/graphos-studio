## Purpose

The chat of the node selected in a run's graph: what the agent of that step run said, thought and
called, shown under the graph and followed live while it runs.

## ADDED Requirements

### Requirement: The selected node shows its chat under the graph

When the node inspector opens a step run, the page SHALL read
`/api/step-runs/<step-run>/transcript?after=0` and show, under the graph, a chat section headed by
the step, its status, a `live` badge while the answer says `live`, and the number of turns. Each
turn SHALL be shown by its kind:

- `user` and `assistant` as message bubbles with their text;
- `reasoning` folded under "Thinking";
- `tool_call` as a card with the tool's name and its arguments, pretty-printed when they are JSON;
- the `tool_result` of the same id folded inside that card, marked when it is an error;
- `step` as a thin marker with its tokens and cost when given;
- consecutive `output` turns as one monospace block;
- `truncated` as a note that the transcript was cut.

Every text SHALL be rendered as plain text and never run. Long blocks SHALL scroll inside the chat,
and each message, argument and result SHALL have a copy action. With no node open, the section SHALL
not be shown.

#### Scenario: A finished agent

- **WHEN** the person opens a passed node whose transcript holds a user prompt, an assistant
  message, a `read` tool call with its result, and a final assistant message
- **THEN** the chat shows the two messages as bubbles and one `read` card with its arguments and
  its result folded inside, in order

#### Scenario: Markup in a result

- **WHEN** a tool result holds `<img src=x onerror=alert(1)>`
- **THEN** the chat shows those characters as text and runs nothing

### Requirement: A running node's chat follows the agent

While the last transcript answer of the open step run says `live: true`, the page SHALL ask again
every 2 seconds with `after` set to the last `next`, and SHALL append only the turns it did not
have, keeping the earlier ones. A `tool_result` that arrives after its `tool_call` SHALL be placed in
that call's card. When the chat is scrolled to its end, it SHALL stay at the end as turns arrive.
When the person has scrolled up, it SHALL keep their position and show a "N new turns" control that
scrolls to the end. Polling SHALL stop when an answer says `live: false`, when another node is
opened, when the inspector or the run is closed, or after a failed read, which shows a notice with a
retry. An answer for a step run that is no longer the open one SHALL be dropped.

#### Scenario: A new tool call arrives

- **WHEN** the open node is running, the chat holds 12 turns and is at its end, and the next answer
  to `after=12` holds a `tool_call` and its `tool_result`
- **THEN** the chat shows 14 turns with the new card at the end, still scrolled to the end

#### Scenario: Reading back

- **WHEN** the person has scrolled up and 3 turns arrive
- **THEN** the position is kept and a "3 new turns" control appears

#### Scenario: The step finishes

- **WHEN** an answer says `live: false`
- **THEN** the `live` badge goes and no further request is sent

#### Scenario: Another node

- **WHEN** the person opens another node while an answer for the first one is in flight
- **THEN** that answer is dropped and only the second node's chat is shown

### Requirement: A node without a transcript says why

When the transcript answer has `source: none`, the chat SHALL show its `unavailable` reason. When the
step run has a log (`/api/step-runs/<step-run>` `log`), the chat SHALL show the log's standard output
and standard error as monospace blocks under a note that they are the raw output of a step run
recorded before transcripts. It SHALL also say that a structured chat needs `trace.mode: content` and
an agent that prints JSON events.

#### Scenario: A run from before

- **WHEN** the person opens a passed delegate node whose transcript answer is `source: none` and
  whose step run has a log
- **THEN** the chat shows the reason, the note, and the log's output

#### Scenario: A console without the route

- **WHEN** the person opens a failed delegate node and the transcript route answers `404`
- **THEN** the chat shows the note that the console serves no transcript yet, the log's standard
  output and standard error, no Retry, and sends no further request

#### Scenario: A human gate

- **WHEN** the person opens a waiting `human` node
- **THEN** the chat says the step has no agent and shows no turns

### Requirement: The studio's agent prints events and still answers

`scripts/mnemo/agent.sh` SHALL run `opencode run --format json`, and the example space
configuration and the README SHALL give the studio's delegates `answer_from: assistant_text`, so a
delegate step's answer is read from the assistant's text and not from the last event.

#### Scenario: A develop step with events

- **WHEN** the `develop` step of `openspec-release` runs through `agent.sh` with the documented
  configuration
- **THEN** its transcript holds the opencode events and its answer holds `head` and `summary` as
  before
