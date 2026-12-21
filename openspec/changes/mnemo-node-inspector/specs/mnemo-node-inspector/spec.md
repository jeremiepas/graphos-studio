## Purpose

The node inspector of the Mnemo page: what a person sees when they open a node of a run's graph
(its status, the run's progress and the trace of its step run), and how the inspector and the graph
view are closed.

## ADDED Requirements

### Requirement: A node opens the node inspector

Clicking a node whose step has a step run, or pressing Enter or Space on it, SHALL open the node
inspector for that step's latest step run, read from `/api/step-runs/<step-run>`. The inspector
SHALL have a header with the step id, the step run's status as a badge with its text, and a close
control labelled "Close the node inspector". It SHALL show a **Status** section with the status,
the reason when there is one, the attempt, the started and ended times, the duration (or the time
running so far for a step run with no end), the card and prompt tokens, and the number of model and
tool calls of the trace summary (or "no trace recorded"). Opening another node SHALL replace the
inspector's content. The selected node SHALL be marked in the graph.

#### Scenario: A passed node

- **WHEN** the person clicks a node whose step run passed at attempt 2, started 10:00:00 and ended
  10:01:30, with 3 model calls and 5 tool calls
- **THEN** the inspector shows `passed`, attempt 2, a duration of 1 min 30 s, the card and prompt
  tokens, `3 model calls` and `5 tool calls`, and the node is marked as selected

#### Scenario: A running node

- **WHEN** the person opens a node whose step run has no `ended`
- **THEN** the Status section shows how long it has been running and no end time

#### Scenario: Keyboard

- **WHEN** a node has focus and the person presses Enter
- **THEN** the inspector opens for that node

### Requirement: The inspector shows the run's progress

The inspector SHALL show a **Progress** section computed from the run's board: the number of
steps passed, failed, running, waiting and not started, out of the total, as text and as a bar
whose segments are not told apart by colour alone. It SHALL say which position the opened step has
in the workflow order (for example "step 4 of 9"). It SHALL follow the run's poll without
refetching the trace.

#### Scenario: Partway through a run

- **WHEN** a run of 9 steps has 3 passed, 1 failed, 1 running and 4 not started, and the person
  opens its fourth step
- **THEN** the Progress section reads 3 passed, 1 failed, 1 running, 4 not started of 9, and
  "step 4 of 9"

#### Scenario: Poll updates progress

- **WHEN** a poll changes a running step to passed while the inspector is open
- **THEN** the Progress figures change and the trace is not fetched again

### Requirement: The inspector shows the trace of the step run

When the inspector opens a step run, the page SHALL fetch `/api/step-runs/<step-run>/trace` once
and show a **Trace** section. With calls, it SHALL list one collapsible entry per model call in
order, headed by its index, duration, prompt and completion tokens and finish reason when
recorded, and holding, each under its own label, the **Prompt** (every message with its role),
the **Thinking** (the call's reasoning, and an assistant message's reasoning), the **Tool calls**
(each with its name, its arguments pretty-printed when they are JSON, and its output, or "no
output recorded") and the **Response**. The last call SHALL be expanded and the others collapsed
when the section opens. A call or trace cut by mnemo's byte caps SHALL say it was truncated and
show the kept beginning. Every text SHALL be rendered as plain text, in a block that scrolls
instead of growing the page, with a copy action. With no calls, the section SHALL show the
`unavailable` reason the route answered, the tool calls of the metadata when there are any, and
that the content is recorded only when mnemo's `trace.mode` is `content`. The section SHALL keep
the "Open the trace ↗" link to the console's step-run page. A failed fetch SHALL show a notice in
the section and leave the rest of the inspector usable.

#### Scenario: A content trace

- **WHEN** the person opens a node whose trace answer holds two calls, the second with reasoning,
  a tool call `read_file` with arguments `{"path":"a.md"}` and output `ok`, and a response
- **THEN** the Trace section lists call 1 collapsed and call 2 expanded, showing its prompt with
  roles, its thinking, `read_file` with the pretty-printed arguments and `ok`, and its response

#### Scenario: Metadata only

- **WHEN** the trace answer has no calls and `unavailable` says the content was not recorded
- **THEN** the section shows that reason, the metadata tool calls, and that content needs
  `trace.mode: content`

#### Scenario: A model wrote markup

- **WHEN** a response holds `<script>alert(1)</script>`
- **THEN** the page shows those characters as text and runs nothing

#### Scenario: Trace route fails

- **WHEN** the trace route answers `503`
- **THEN** the Trace section shows the notice and the Status and Progress sections stay shown

### Requirement: The inspector and the graph view can be closed

The inspector's close control, or Escape while focus is in the inspector, SHALL close it: the
graph SHALL take the full width of the graph view, the node SHALL no longer be marked, the zoom and
pan SHALL be kept, and focus SHALL return to the node that was opened. The graph view SHALL have a
close control labelled "Close the run"; it, or Escape while the graph has focus and no inspector is
open, SHALL clear the selected run, so the run list takes the page and the run's row keeps focus.
Closing MUST NOT write, and a response that arrives for a closed inspector or run SHALL be
dropped.

#### Scenario: Close the inspector

- **WHEN** the inspector is open at 200% zoom and the person presses its close control
- **THEN** the inspector is gone, the graph fills the view at 200% and focus is on the opened node

#### Scenario: Escape twice

- **WHEN** the inspector is open, focus is in it, and the person presses Escape twice
- **THEN** the first press closes the inspector and the second closes the run, back to the run list

#### Scenario: A late trace answer

- **WHEN** the person closes the inspector before its trace answer arrives
- **THEN** the answer is dropped and the inspector stays closed

### Requirement: A selected run takes the page and the graph takes the width

While a run is selected, the page SHALL hide the spaces and runs columns so the detail area takes
the full width, and closing the run SHALL bring them back. The graph SHALL span the full width of
the detail area, and the proposal and the conversation SHALL sit below it, not in a column beside
it. With the inspector open, the inspector SHALL be a right panel of width
`clamp(380px, 32vw, 520px)` next to a graph of at least 480 px, and below 1100 px it SHALL sit under
the graph. The legend SHALL stay a wrapped horizontal line under the graph. The graph viewport SHALL
be as tall as its content needs at the fitted scale, at most 70% of the window height. A workflow
with more than 5 layers and more than twice as many layers as its widest layer has rows SHALL wrap
its layers into bands, so a 14-step chain fits at 70% or more in a 1000 x 500 viewport. A node's
label SHALL show the whole step id up to 18 characters, cut with an ellipsis beyond, with the whole
id as its tooltip. A duration of a day or more SHALL read in days and hours, and an open step run
whose status is `waiting` or `queued` SHALL read "waiting for", not "running for".

#### Scenario: Focus mode

- **WHEN** the person selects a run
- **THEN** the spaces and runs columns are hidden, and the "Close the run" control shows them again

#### Scenario: A long chain

- **WHEN** a run of 14 steps in one chain is shown in a 1000 x 500 viewport
- **THEN** the layers wrap into 3 bands and Fit gives a scale of at least 0.7

#### Scenario: A step waiting for a person

- **WHEN** an open step run is `waiting` and has run for 489 hours
- **THEN** the Status section reads "waiting for 20 d 9 h"
