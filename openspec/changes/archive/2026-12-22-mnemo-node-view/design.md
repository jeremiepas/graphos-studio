## Context

See proposal.md for the why. What exists, read on 2026-12-01:

- **The page.** `src/Mnemo/GraphView.elm` draws the run graph and, at its right
  (`mnemo-graph-side`), `viewStepRun`: the key, status, attempt, tokens and reason of the step run
  opened by `OpenStepRun <key>`. Only a node with a step run sends that message. `State.elm` keeps
  one `stepRun : Maybe StepRunDetail`. The page already holds, per run, the graph (`nodes` with
  `executor`, `foreach`, `layer`; `edges` with `implied`), the steps with their step runs
  (`attempt`, `item`, `key`, `status`), and `/api/inbox` (`Api.getInbox`, `Decode.Decision`).
- **The writes it has.** `Api.writes` lists them; a test fails when a write is sent that the list
  does not name. Approve and answer post the console's inbox routes (`approveRoute`,
  `answerRoute`).
- **`mnemo-run-controls`** (not started) adds the log to the node panel, the four control posts,
  the name asked once, one pending control per run, and `controlsFor : Run -> List Control`.
- **mnemo `origin/main` `7348255`.** `POST /api/runs/<run>/{pause,rerun,resume,cancel}` take a
  JSON body with `by` and an optional `note` (`Console.hs:1199-1212`); a rerun's note is recorded
  on the grant, and a step run lists its `grants` with `by`, `at` and `note` (`Console.hs:896-900`).
  The trace of a step run (`ConsoleTrace`: mode, metadata, reference, unavailable, calls; a call
  holds messages, response, reasoning, tool outputs) is rendered in HTML only.

## Goals / Non-Goals

**Goals:** one place per node for its state, its actions and its explanation; every action a
write the console already has; rules that are pure and tested over every status; the dialog read
only when asked.

**Non-Goals:** a write that acts on one step alone; a second way to send a control; storing the
dialog; drawing a graph the page cannot derive from what it holds; replacing the thread or the run
header.

## Decisions

1. **The node view replaces the side panel; it is not a dialog and not a page.** The panel at the
   right of the graph becomes the node view, with the rail as its right column (above the content
   under 1100 px, so the actions stay first).
   *Rejected:* a modal (it hides the graph the node belongs to, and the rail would be trapped with
   it); a route of its own (the page has no router, and a node has no meaning outside its run).

2. **The selection is a step, not a step run.** The model keeps `selectedStep : Maybe String` and
   `pickedStepRun : Maybe String`; the shown step run is the picked one, else the latest of the
   step in the run detail. This is what lets a node without a step run open, and an attempt 2
   appear without a click. `OpenStepRun` and `stepRun` go.
   *Rejected:* keeping the step-run key as the selection (a rerun would leave the view on the old
   attempt, and a pending node could not be selected).

3. **One pure function gives the rail.** `actionsFor : Run -> Step -> List StepRun -> List Decision
   -> Set String -> List Action`, in its own module with no `Html`, built on `controlsFor` of
   `mnemo-run-controls` for what the run allows. The `Set` holds the step runs decided in this
   session (the second rule of *Run*). An unknown status falls to `[ Debug ]`.
   *Rejected:* a condition per button in the view (untestable as a table, and the header and the
   rail would drift); disabled buttons with a reason (the rule of `mnemo-run-controls` is that a
   control the status does not allow is not shown, and a rail of six greyed buttons hides the one
   that works).

4. **Stop cancels and Run resumes: the rail adds no act of its own.** mnemo cannot stop or run one
   step. *Stop* is the cancel of the run and says so in its confirmation; *Run* is the resume of
   the run and says so on the button's help text.
   *Rejected:* *Stop* as a pause (a pause is undone by a resume, and `mnemo-run-controls` already
   names the cancel "Stop": one word, one act; Pause stays in the header); asking mnemo for
   step-scoped writes (new use cases and a new rule for what counts in a run, for a view).

5. **Negotiate on a finished node is a rerun with a note.** The rerun route already takes `note`
   and records it on the grant, for a passed node as for a failed one, and its answer has a
   fixture (`control-rerun.json`).
   *Rejected:* the retry route (`POST /runs/<run>/retry`: form-encoded, refused unless the run is
   failed and the step is the one whose last attempt failed, `UseCase/Retry.hs`); waiting for
   `mnemo-gate-revision` for every case (it covers a waiting approval only, and is not merged).
   At a waiting approval, Negotiate opens what `mnemo-decisions` specifies and adds nothing.

6. **Accept reuses the thread's forms and its state.** The approve and answer forms the thread
   draws (`GraphView.viewThread`, over `Thread.elm`) become functions both views call, over the
   same decisions and the same name (`by`) in the model, so a decision made in one shows in the
   other and cannot be posted twice.
   *Rejected:* a second form in the node view with its own state.

7. **Debug takes the place of the graph.** The graph area shows either the run graph or the Debug
   view (`debugOf : Maybe String`, the step); the node view stays at the right, so the actions are
   usable while reading. The viewport of the run graph is not touched, so Back restores it.
   *Rejected:* a modal over the page (a dialog of up to 2 MiB needs the width, and the rail would
   be hidden); a third column (too narrow at 1100 px).

8. **The dependencies are derived in the page.** One function over the edges gives the ancestors
   and the descendants of a step; the same function gives the steps a rerun reopens (the
   descendants and the node), replacing the walk of `mnemo-run-controls` decision 1. The subgraph
   is laid out by `Layout.elm` as the run graph is.
   *Rejected:* a mnemo route for the subgraph (a list the page can compute from what it has).

9. **The dialog is read on demand and kept for one step run.** `Api.getTrace` is sent when Debug
   opens or the shown step run changes, and by *Reload*; the model holds the trace of the shown
   step run only and drops it when Debug closes. Each call is a `details` element, the last one
   open; texts are `pre` with Elm text nodes, never `innerHTML`, never a link.
   *Rejected:* adding the trace to the step-run read (mnemo keeps it out for its size,
   `Console.hs:560-561`); polling it (a finished step run's trace does not change, and a running
   one is not in scope).

10. **The trace contract is mnemo's, and the decoder waits for it.** The page needs: the mode, the
    reason when the content is unavailable, and the calls in order (messages with role, response,
    reasoning, tool outputs). The route and the field names are whatever the mnemo change merges;
    the decoder is written against its fixture, ignores fields it does not know, and treats a
    missing optional field as absent. A `404` is "not served", as the heartbeats view does for its
    route.
    *Rejected:* a provisional fixture (the rerun buttons of `mnemo-space-workflow` were written
    against one and are still hidden).

11. **Module names.** `Mnemo.NodeActions` (the pure rules), `Mnemo.NodeView`, `Mnemo.DebugView`
    (not `Mnemo.Debug`, which reads as the core module `Debug`),
    `Mnemo.Dependencies` (ancestors, descendants, blocking).

## Risks / Trade-offs

- [A person reads *Stop* as "stop this step"] → the confirmation's first line says the whole run
  is cancelled and cannot be resumed, and names the run.
- [*Run* resumes every step that is ready, not only the node] → the help text of the button says
  "resumes the run"; the answer shows the run, not the node.
- [A rerun or a negotiate reopens steps with effects outside the graph (a commit, a pull request)]
  → the reopened steps are listed by name before the confirmation, as in `mnemo-run-controls`.
- [This change and `mnemo-run-controls` both rewrite the node panel] → this one runs after it is
  merged and moves its code; task 1.2 checks it.
- [Three open changes modify *The page stays usable when the API fails*] → `mnemo-decisions` and
  `mnemo-space-workflow` are already in the text this delta starts from; task 8.3 copies the block
  again from `openspec/specs` before the archive, so a change archived in between is not undone.
- [A dialog of 2 MiB in the DOM] → calls are collapsed but the last; if the page stutters on the
  live check (task 8.2), a call's text is cut at a fixed length with a *Show all*.
- [A model's text holds a secret the console did not redact] → the page cannot know; it shows what
  the console serves and stores nothing.
- [The trace route is not proposed in mnemo] → this change does not start before it is merged;
  tasks 7.2 to 7.4 come last and stand alone, so they can leave for a change of their own if the rest must
  ship first.

## Migration Plan

`viewStepRun`, `OpenStepRun` and `stepRun` are removed in the same pull request; nothing is stored
by the page, so there is no data to move. Rollback is the revert of the pull request.

## Open Questions

- Should Pause join the rail once the view is used? It changes no rule here: one more action in
  `actionsFor`.
- Should the Debug view also list the card of the step run (what was shown and what was left out)?
  The messages of the dialog already hold what was shown.
