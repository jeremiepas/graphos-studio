## Why

The node view offers *Rerun* and *Negotiate* on a failed step, and both call
`POST /api/runs/<run>/rerun`. A rerun note is only recorded: the new attempt starts with the same
prompt as the one that failed, so it often fails the same way. mnemo already has the mechanism on
the CLI, `mnemo retry <run> <step> --note TEXT`, which grants one more attempt that is told the
note (`ctxPreviousNote`), and the console serves it as the form route `POST /runs/<run>/retry`.
The studio never calls it (graphos-studio #51).

## What Changes

- **The rail offers *Retry with a note*** on a failed step of a failed run. Its panel shows the
  failure reason and the last lines of the failed attempt's log, a name field (the page's `by`) and a
  multi-line note for the agent (optional).
- **Sending it retries, then resumes.** The page posts `by`, `step` and `note` to
  `POST /runs/<run>/retry` (URL-encoded form, `X-CSRF-Token`, `Accept: application/json`), then, only
  if the console granted it, `POST /api/runs/<run>/resume` so the run continues from the failed step.
  Passed steps are not run again.
- **Refusals are inline.** A `409` (run not failed, a process holds the run, step not failed, human
  step, missing `by`) is shown beside the control with the console's reason and nothing else is
  sent; a resume refused after a recorded retry says so.
- **The note shows on the new attempt**: the step run's *Grants* already lists it.
- `Api.writes` lists `POST /runs/<run>/retry`.

Non-goals: the `/api` form of the retry route, the note reaching `command` and `delegate` steps
and the note of a rerun are backend work in poc-graphos #93; until it lands the note reaches
`llm` steps only (as `previous_note`). A retry of a whole failed run from the run header and the
run list is left for a later change.

## Impact

`src/Mnemo/{RunControl,Api,State,NodeActions,NodeView}.elm`,
`src/Studio/DesignSystem/Components.elm` (a `textArea`), tests, README.
