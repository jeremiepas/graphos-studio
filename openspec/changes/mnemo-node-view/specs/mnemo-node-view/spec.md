## Purpose

The view a node of a run's graph opens on the Mnemo page: what the step did, the actions a person
can run on it from a rail on its right, and a Debug view that shows the dependencies of the node
and the dialog its step had with the model.

## ADDED Requirements

### Requirement: A node opens its view

Selecting a node of the run graph, by a click or by Enter or Space when the node has focus, SHALL
open the node view of that node, in the panel to the right of the graph on a viewport at least
1100 px wide and below the graph on a narrower one. The view SHALL show the step's id, its
executor, whether it fans out, and its status as a text. When the step has step runs, the view
SHALL list them by attempt, and by item for a fan-out step, SHALL select the latest by default,
SHALL let the person select another, and SHALL show for the selected one what the node panel of
`mnemo-run-controls` shows (the status, the attempt, the token use, the output, the reason and the
log), read from `/api/step-runs/<step-run>`. A node whose step has no step run SHALL open too and
SHALL say that the step has not run. The selected node SHALL be marked in the graph by more than
its colour. The view SHALL stay open, on the same node, when the run is polled again, and SHALL
select the new latest step run when one appears unless the person selected another; Escape, or
selecting another run, SHALL close it. When the read of the step run fails, the view SHALL keep the
node's status and its rail and SHALL show the notice of that read with a retry.

#### Scenario: A passed node

- **WHEN** a person clicks a node whose step passed at attempt 1
- **THEN** the view opens to the right of the graph with the step's id, its executor, `passed`,
  attempt 1 selected, its tokens, its output and its log

#### Scenario: A node that never ran

- **WHEN** a person clicks a node whose step is `pending` and has no step run
- **THEN** the view opens, says the step has not run, requests no step run, and shows its rail

#### Scenario: A second attempt appears

- **WHEN** the view shows attempt 1 as the latest and a poll returns an attempt 2 for the step
- **THEN** the view stays open and shows attempt 2, and attempt 1 can still be selected

#### Scenario: An earlier attempt is kept

- **WHEN** the person selected attempt 1 of a step that has two, and the run is polled again
- **THEN** the view still shows attempt 1

#### Scenario: Keyboard

- **WHEN** a node has focus and the person presses Enter, then Escape
- **THEN** the view opens, then closes and the focus returns to the node

### Requirement: The rail offers the actions the node's state allows

The node view SHALL carry, on its right, a rail of actions in this order: *Stop*, *Run*, *Rerun*,
*Accept* (named *Answer* when the node waits on a question), *Negotiate*, *Debug*. An action SHALL
be shown only when the state allows it, by these rules, and an action a rule does not allow MUST
NOT be shown:

- *Stop*: the step is `running` or `waiting`, and the run is not `passed`, `failed` or `cancelled`.
- *Run*: the run is `stopped` or `abandoned` and the step is not `passed`, `failed` or `skipped`;
  or the console recorded, in this session, an approval or an answer for the node's step, until a
  poll shows the run held by a process or the step no longer `waiting`.
- *Rerun*: the latest step run of the step is `passed` or `failed`, and the run is not `cancelled`.
- *Accept* or *Answer*: `/api/inbox` holds a waiting approval or a waiting question for the node's
  step.
- *Negotiate*: the rule of *Rerun* holds; or `/api/inbox` holds a waiting approval for the node's
  step that says changes can be asked.
- *Debug*: always.

The rules SHALL depend only on the run, the step, its step runs and the inbox the page already
holds. A status the page does not know SHALL allow *Debug* only. Each action SHALL be a button with
a text label, reachable by keyboard in the order above.

#### Scenario: A running node

- **WHEN** the node's step is `running` in a `running` run
- **THEN** the rail shows *Stop* and *Debug*, and nothing else

#### Scenario: A failed node

- **WHEN** the node's latest step run is `failed` in a `failed` run
- **THEN** the rail shows *Rerun*, *Negotiate* and *Debug*

#### Scenario: A waiting approval

- **WHEN** the node's step waits on an approval that does not say changes can be asked
- **THEN** the rail shows *Stop*, *Accept* and *Debug*, and no *Negotiate*

#### Scenario: A pending node of a stopped run

- **WHEN** the run is `stopped` by `paused` and the node's step is `pending`
- **THEN** the rail shows *Run* and *Debug*

#### Scenario: A cancelled run

- **WHEN** the run is `cancelled`
- **THEN** the rail of each of its nodes shows *Debug* only

#### Scenario: An unknown status

- **WHEN** the step's status is a word the page does not know
- **THEN** the rail shows *Debug* only

### Requirement: Stop, Run and Rerun are the controls of the run

*Stop* SHALL say that it cancels the whole run and not the step alone, SHALL ask for a confirmation
and a reason, and SHALL post `/api/runs/<run>/cancel`. *Run* SHALL say that it resumes the run and
SHALL post `/api/runs/<run>/resume`. *Rerun* SHALL first show the steps it reopens (the node and
every node that depends on it in the graph), ask for a confirmation, and post `{"by", "step"}` to
`/api/runs/<run>/rerun`. Each SHALL be sent, shown as sent, and answered by the rules of the
requirement *A control shows what the console recorded* of `mnemo-run-controls`; a control pending
for a run, in the run header or in a rail, SHALL disable every other control of that run until the
console answers. The node view MUST NOT show an action as done before the console's answer, and
MUST NOT post a route the console does not serve for the run.

#### Scenario: Stop a running node

- **WHEN** a person chooses *Stop* on a running node, gives the reason "wrong branch" and confirms
- **THEN** the confirmation said that the run is cancelled, the cancel is posted with the name and
  the reason, and after `200` the view shows the run as the console returned it

#### Scenario: Run a stopped run from a node

- **WHEN** a person chooses *Run* on a pending node of a run `stopped` by `paused`, and the console
  answers `200` with a launch
- **THEN** the resume is posted once, the view shows the run the console returned with the launch's
  pid, and the next poll shows the node's new status

#### Scenario: Rerun from the rail

- **WHEN** a person chooses *Rerun* on passed node `b` of `a → b → c`, `a → d`, and confirms
- **THEN** the view listed `b` and `c` before the confirmation, and posts the rerun of `b` without
  a note

#### Scenario: A control is already pending

- **WHEN** a pause sent from the run header has no answer yet
- **THEN** the actions of the rail that post a control are disabled, and *Debug* is not

#### Scenario: A refused control

- **WHEN** a rerun answers `409`
- **THEN** the view shows the console's reason, keeps the node as it was, and offers the action
  again

### Requirement: Accept decides the step that waits

For a node that waits on an approval, *Accept* SHALL show the text of the gate and post the
approval to the console's own write route for that step run, with the person's name. For a node
that waits on a question, *Answer* SHALL show the question and the form drawn from its answer
schema, and post the answer to the console's own route. Both SHALL use the forms, the requests and
the outcomes of the requirement *A question or a gate is shown with an inline answer or approve
control* of `mnemo-new-proposal`: the item is shown as decided only after `200`, with the author and
the time the console recorded; `409` shows the decision that won and its author; `422` shows the
console's message and keeps what was typed; `401` shows the session-expired message. A decision
recorded from the rail SHALL show as decided in the thread, and one recorded from the thread SHALL
show as decided in the node view, without a second write.

#### Scenario: Accept a gate from its node

- **WHEN** a person opens the node of the `accept-proposal` gate, which waits, and chooses *Accept*
  with their name
- **THEN** the approval is posted once, the view shows who approved and when, and the rail offers
  *Run*

#### Scenario: Answer a question from its node

- **WHEN** the node waits on a question whose schema holds `direction` as a string
- **THEN** the rail shows *Answer*, the form has a field for `direction`, and posting it writes the
  answer

#### Scenario: Another decision won

- **WHEN** the console answers `409` to an approval posted from the rail
- **THEN** the view shows the decision that won and its author, and no longer offers *Accept*

#### Scenario: Decided in the thread

- **WHEN** the gate of the selected node is approved from the thread of the New proposal panel
- **THEN** the node view shows the approval with its author and offers no *Accept*

### Requirement: Negotiate sends a step back with a note

For a node whose latest step run is `passed` or `failed`, *Negotiate* SHALL ask for a note that
says what to do differently, SHALL show the steps the rerun reopens, and on confirmation SHALL post
`{"by", "step", "note"}` to `/api/runs/<run>/rerun`. The note is required: with an empty or blank
note the action SHALL be disabled and nothing SHALL be posted. After `200`, and once the step run
of the new attempt lists it, the view SHALL show the grant: its author, its time and its note. For
a node that waits on an approval, *Negotiate* SHALL open the request for changes of
`mnemo-decisions`, and only when the inbox item says changes can be asked; this capability adds no
write for it, and MUST NOT show or post it for an item that does not offer it.

#### Scenario: Send a passed node back

- **WHEN** a person chooses *Negotiate* on passed node `b` of `a → b → c`, writes "split the page
  in two" and confirms
- **THEN** the view listed `b` and `c`, and the rerun of `b` is posted with the name and that note

#### Scenario: The note of the new attempt

- **WHEN** the rerun answered `200` and the step run of attempt 2 holds a grant by `ana` with the
  note "split the page in two"
- **THEN** the view of attempt 2 shows that `ana` asked for it, when, and the note

#### Scenario: No note

- **WHEN** the note holds only spaces
- **THEN** the confirmation is disabled and nothing is posted

#### Scenario: A gate that cannot be sent back

- **WHEN** the node waits on an approval whose inbox item does not say changes can be asked
- **THEN** the rail shows no *Negotiate* and no request for changes is posted

### Requirement: Debug shows the dependencies of the node

*Debug* SHALL open a Debug view in the place of the run graph, with the node view kept beside it.
The Debug view SHALL draw, from the graph and the statuses the page already holds and without a
new request, the node, every step it depends on directly or through other steps, and every step
that depends on it, with the edges between them; a step that is neither SHALL not be drawn. Each
step SHALL carry its status as a colour and a text, an implied edge SHALL be drawn as in the run
graph, and the node SHALL be marked as the one debugged. For a node whose step has not finished,
each step it depends on that is not `passed` or `skipped` SHALL be marked as blocking it, with a
text that names the step and its status. Selecting a step in the Debug view SHALL make it the
debugged node and the node of the node view. A *Back to the run graph* action, and Escape, SHALL
close the Debug view and show the run graph with the zoom and the pan it had. A poll SHALL update
the statuses and keep the Debug view open.

#### Scenario: Upstream and downstream

- **WHEN** a person debugs `join` in a graph with the edges `plan → left`, `plan → right`,
  `left → join`, `right → join`, `join → fan`, `join → after` and an implied `plan → after`
- **THEN** the Debug view draws `plan`, `left` and `right` before `join`, `fan` and `after` after
  it, and the implied edge in the implied style

#### Scenario: An unrelated step

- **WHEN** a person debugs `left` in that graph
- **THEN** the Debug view draws `plan`, `left`, `join`, `fan` and `after`, and not `right`

#### Scenario: What blocks a pending node

- **WHEN** a person debugs pending node `d` that depends on `b`, `failed`, and on `c`, `passed`
- **THEN** the Debug view says that `b` (`failed`) blocks `d`, and does not say it of `c`

#### Scenario: Back keeps the graph

- **WHEN** the run graph was zoomed to 200%, a person opens Debug, then chooses *Back to the run
  graph*
- **THEN** the run graph is shown at 200% with the same pan and the node still selected

### Requirement: Debug shows the dialog with the model

The Debug view SHALL show the dialog of the selected step run, read from the trace route the
console serves for a step run. The read SHALL be made when the Debug view opens or the selected
step run changes, and on a *Reload* action; it MUST NOT be made before Debug is opened and MUST NOT
be polled. The dialog SHALL show each model call in the order the console gives, numbered, with
the messages sent, each with its role, then the response, then the reasoning and the name and
output of each tool call when the console returns them. Every text of the dialog MUST be rendered
as text, in scrollable blocks, and nothing it holds MUST be run or followed. The view SHALL say, in
words, each case where there is no dialog: the trace mode did not keep the content (naming the
mode); the console says the content is unavailable (showing its reason); the step run made no
model call; the step has no step run; the console does not serve the route (`404`). A failed read
SHALL show a notice with a retry and SHALL keep the dependencies and the node view. The page MUST
NOT add to, or undo, the redaction of the console.

#### Scenario: Two model calls

- **WHEN** the trace of the step run holds two calls, the first with a system and a user message
  and a response, the second with a tool output and a response
- **THEN** the dialog shows call 1 with its two messages and their roles, then its response, then
  call 2 with the tool's name and output, then its response

#### Scenario: A mode without content

- **WHEN** the trace says its mode is `sizes`
- **THEN** the dialog says that the content of the calls was not recorded in mode `sizes`, and
  shows no call

#### Scenario: An expired trace

- **WHEN** the trace says the content is unavailable, with a reason
- **THEN** the dialog shows that reason

#### Scenario: A command step

- **WHEN** the step run made no model call
- **THEN** the dialog says so, and the dependencies are shown

#### Scenario: A console without the route

- **WHEN** the trace route answers `404` for a step run that exists
- **THEN** the dialog says that this console does not serve the dialog, and no notice of failure
  is shown

#### Scenario: Markup in a response

- **WHEN** a response holds `<script>` text and a link
- **THEN** the dialog shows them as text, runs nothing and makes no link

#### Scenario: Nothing is read before Debug

- **WHEN** a person opens a node view and does not choose *Debug*
- **THEN** the trace route is not requested

### Requirement: The view follows the design system and is tested

The node view and the Debug view SHALL use the token stylesheet and the components of
`Studio.DesignSystem`, with no colour literal outside `Studio.DesignSystem.Tokens.elm`. The node,
its attempts, every action of the rail, every confirmation and the Debug view SHALL be reachable
and operable by keyboard, with a visible focus and a label; every status and every state SHALL
have a text so it is not colour alone. The suite SHALL test: the rule that gives the actions of a
node, over every run status, every step status and every kind of waiting item; the steps a rerun
reopens; the steps the Debug view draws and the ones it marks as blocking; the request of each
action; and the decoder of the trace against a fixture copied byte for byte from `poc-graphos`
`origin/main` `mnemo/test/fixtures/console-api`, named after its source. No fixture of this
capability SHALL be written by hand. `elm-review` and the CI build of the Mnemo entry SHALL pass.

#### Scenario: A changed shape

- **WHEN** a field of the trace fixture is renamed and the decoder is not changed
- **THEN** the decoder test fails

#### Scenario: Keyboard

- **WHEN** the view is driven by keyboard only
- **THEN** a node can be opened, an action of the rail confirmed and sent, and Debug opened and
  closed

#### Scenario: A colour literal

- **WHEN** a module of the view holds a colour literal
- **THEN** the token lint fails
