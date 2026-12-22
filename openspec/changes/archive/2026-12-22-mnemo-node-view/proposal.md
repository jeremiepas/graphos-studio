## Why

On the Mnemo page a person clicks a node of a run's graph and gets a small panel: the step run's
status, its attempt and its tokens. What they can do about that node is somewhere else, or nowhere.

- **The acts are scattered.** Approving a gate is in the thread of the New proposal panel
  (`mnemo-new-proposal`). Rerunning a node and stopping a run are specified by `mnemo-run-controls`
  (0/11 tasks, read 2026-12-01) as one button in the node panel and four in the run header. Asking
  for another solution is specified by `mnemo-decisions` (0/28 tasks) in a list of its own. Nothing
  puts the acts of one node next to that node.
- **A node that never ran cannot be opened.** `mnemo-workbench` says "a node without one [a step
  run] SHALL not be clickable", so the page cannot say why a pending node does not run, nor offer
  to run it.
- **Nothing explains a result.** To see which steps a node waits for, a person reads the whole
  graph. To see what a delegate asked the model and what the model answered, they leave the page
  for the step page of the Haskell console: read on 2026-12-01 at `poc-graphos` `origin/main`
  `7348255`, the trace is rendered there (`Console.hs:2002-2067`) and "is not part of this route"
  for `/api/step-runs/<step-run>` (`Console.hs:560-561`).

On 2026-12-01 the person asked for one view, opened by a click on a node, with on its right the
actions they can run (stop, run, rerun, accept, negotiate, debug), where debug shows the graph of
dependencies and the dialog with the model. mnemo `main` now serves the four run controls and the
step-run log, so most of that view needs no new route.

**The hypothesis, not a result:** with a node's state, its actions and its explanation in one
place, a person acts on a node without a terminal and without the Haskell console. Nothing here is
measured; task 1.1 records the clicks and tools the same acts take today.

## What Changes

- **Every node opens a node view.** A click (or Enter) on any node of the run graph opens the view
  of that node in the panel to the right of the graph: the step, its executor, its status, its
  attempts, and for the selected attempt what `mnemo-run-controls` shows (tokens, output, reason,
  log). A node that never ran opens too and says so.
- **An action rail on the right of the view.** In a fixed order, only the actions the node's state
  allows:
  - **Stop**: cancels the run, with a confirmation and a reason, when the node is running or
    waiting.
  - **Run**: resumes the run, when the run is stopped or abandoned and the node has not finished,
    or after a decision recorded on the node.
  - **Rerun**: reruns from the node, after the list of the steps it reopens, when the node passed
    or failed.
  - **Accept**: approves the gate the node waits on; for a question, **Answer** with its form.
  - **Negotiate**: sends the node back with a note that says what to do differently. For a node
    that passed or failed, a rerun that carries the note; at a waiting approval, the request for
    changes of `mnemo-decisions`, only when the console offers it.
  - **Debug**: always.
- **A Debug view.** It takes the place of the run graph and keeps the node view beside it. It
  shows the node's dependencies as a graph (the steps it depends on and the steps that depend on
  it, with their statuses, and which ones block a node that has not run), and the dialog with the
  model: each model call of the attempt in order, with the messages sent, the response, and the
  reasoning and tool outputs when they were recorded.
- **What the console says is what the view shows.** The rail sends nothing of its own invention:
  each action is a write the console already has, sent and answered by the rules of
  `mnemo-run-controls` and `mnemo-new-proposal`. One control is pending per run, in the header and
  in the rail together.
- **The allowed writes name the run controls.** `mnemo-workbench` lists what the page may write;
  the four controls of a run are added to that list (`mnemo-run-controls` sends them without
  naming them there).

Not in this change: a new write in mnemo (no step can be run or stopped alone: Run resumes the
run, Stop cancels it); Pause, which stays in the run header; the request for changes itself
(`mnemo-decisions` and `poc-graphos` `mnemo-gate-revision`, not merged); the trace route of the
console (a mnemo change to propose in `poc-graphos`); the card of a step run (what the step was
given, already in the messages of the dialog); live streaming of a log or of a dialog; editing a
step, a parameter or a workflow; a view per item of a fan-out step beyond choosing its step run.

## Capabilities

### New Capabilities

- `mnemo-node-view`: the view a node of the run graph opens, its attempts, the action rail and
  which action each state allows, how Stop, Run, Rerun, Accept and Negotiate are sent and
  confirmed, and the Debug view with the dependencies of the node and the dialog with the model.

### Modified Capabilities

- `mnemo-workbench`: *The graph of a run is drawn read-only from its route* made only a node with
  a step run clickable, to show three fields; every node now opens the node view. *The page stays
  usable when the API fails* lists the writes the page may send; it now names the controls of a
  run.

## Impact

- **Code**: `src/Mnemo/**` (a module for the node view and its rail, one for the Debug view;
  `GraphView.elm` loses `viewStepRun`; `State.elm`, `Api.elm` and `Decode.elm` gain the selection
  of any node, the note of a rerun and the trace), `tests/Mnemo/**`, `README.md`. No new Elm
  dependency is expected; task 2.1 confirms it.
- **Depends on `mnemo-run-controls`** (this repository, not started): the log, the four control
  posts, the name asked once, the pending control and the answers. This change moves its node
  panel into the node view and its *Rerun from here* into the rail.
- **Depends on a trace route in mnemo** that does not exist and is not proposed: the dialog needs
  the model calls of a step run as JSON, on a route fetched on demand (the open question of
  `poc-graphos` `mnemo-console-in-studio` `design.md:182`). The domain type exists
  (`Mnemo/Domain/Console.hs:201-227`); only the route and its fixture are missing.
- **The run of this change starts after both are merged**, and copies mnemo's fixtures then. If
  the dialog must not hold the rest back, tasks 7.2 to 7.4 are the part to move to a change of
  their own.
- **Security.** The dialog and the log are text a model or a program wrote: they are rendered as
  text and never run. The redaction is the console's; the page adds no credential and no origin.
  Stop and Rerun have consequences outside the page (a cancelled run, steps that run twice), so
  each asks for a confirmation that names what it does.
