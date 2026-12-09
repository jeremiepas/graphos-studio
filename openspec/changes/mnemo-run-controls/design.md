## Context

See proposal.md. The Mnemo page (`src/Mnemo/App.elm`) polls `/api/runs`, `/api/runs/<run>` and
`/api/runs/<run>/graph`, and on a node click reads `/api/step-runs/<step-run>`. Its only write today
is `POST /api/session/space` with `X-CSRF-Token`, plus the hidden reruns of `mnemo-space-workflow`
written against provisional fixtures. mnemo's `step-run-log` adds `log`/`log_pruned` to the step-run
route; `run-pause-rerun` adds `POST /api/runs/<run>/{pause,rerun,resume,cancel}`, JSON in and out,
answering at once with the run object and an optional `launch`.

## Goals / Non-Goals

**Goals:** see a node's log; rerun a node and what follows it; pause, resume, stop, and rerun from
the last failure; every control confirmed by the console's answer; tested against mnemo's real
fixtures.

**Non-Goals:** orchestrator rerun; killing a process; parameters; live logs; new routes in mnemo.

## Decisions

1. **The reopened steps are computed in the page from the graph.** The graph route already gives
   the edges; the page walks them from the node to list what a rerun reopens before the person
   confirms. mnemo computes the same set (its `dependentsOf`) when it records the grant, and the
   answer is what the page then shows.
   *Rejected:* asking mnemo for a preview route (one more route for a list the page can derive).
2. **`by` is asked once per session and kept in memory.** The controls need a name for mnemo's
   record; the page asks the first time, keeps it in the model (not storage), and shows it in each
   confirmation.
3. **One pending control at a time per run.** A control in flight disables the others for that run
   until the answer; this prevents a pause and a rerun crossing.
4. **Controls follow `status` and `stopped_by` through one pure function**, `controlsFor : Run ->
   List Control`, unit-tested over every status, so a new status shows no control rather than a
   wrong one.
5. **Logs render as text in a `pre`.** Elm escapes text nodes; no `Html.Attributes.property
   "innerHTML"`, no markdown rendering.
6. **Fixtures are copied, never written by hand.** The tolerant-decode change showed what a
   hand-written fixture hides; every new fixture is a byte copy of mnemo's, with a comment line in
   the test naming the source path and commit.

7. **The process line is read-only and derived only from `process`.** The page never infers a
   holder from `status`; `abandoned` comes from mnemo (its `answerOf`), so the page and `mnemo status`
   agree. A run without `process` comes from an older console and is shown as before.

## Risks / Trade-offs

- [A rerun reopens steps with side effects] → the confirmation lists them by name.
- [Launch takes a moment to hold the lock] → after `200` the page shows the console's run and the
  next poll shows `running`; until then the run shows `stopped` by `rerun` with the pid.
- [mnemo routes change in review] → the run of this change starts only after both mnemo changes are
  merged, and copies their fixtures then.

## Migration Plan

The provisional rerun fixtures and their decoder branch are removed in the same pull request.

## Open Questions

None.
