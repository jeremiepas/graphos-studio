## Context

See proposal.md - Why. The node panel is `viewStepRun` in `src/Mnemo/GraphView.elm`, fed by
`GET /api/step-runs/<step-run>` (`Decode.stepRunDetailDecoder`). The console's rerun write is
`POST /api/runs/<run>/rerun` (`poc-graphos` `mnemo/README.md`, *The console's controls of a run*):
`{"by", "step"}` or `{"by", "last_failed": true}`, `note` optional; `200` answers the run object
of `/api/runs/<run>` plus `launch`; a refusal answers `409` with `{error, run}`, `400`, `403`,
`404` or `503`. The run object carries `stopped_by` and `process.held`, which the page did not
decode until now.

## Goals / Non-Goals

**Goals:** the four issues on the routes served today, without an optimistic update, with every
write named and confirmed by the console.

**Non-Goals:** pause, resume, stop and the process line (`mnemo-run-controls`); the action rail
(`mnemo-node-view`); a queue that does not launch (no console route; see Decision 3).

## Decisions

1. **A pure `Mnemo.RunControl` module.** The availability rules, the request (route, headers, JSON
   body) and the answer decoding live in one module with no `Cmd`, so the tests read the request a
   press would send, as `Api.deliveryApproval` and `Api.orchestratorWrite` already do. *Alternative:*
   inline in `State.elm`, rejected: the rule would be untestable without HTTP, and the views and the
   update must share it (`State.rerunAvailability`) so a stale button sends nothing.
2. **`output` kept, `outputText` added.** `Format.pullRequest` and `Thread.texts` read `output` as a
   JSON-string output; changing that field to carry objects would change the pull-request link and
   the thread texts. The panel reads a second field, `outputText`: a string as itself, any other
   value `Json.Encode.encode 2`. A rendered string, not a `Json.Decode.Value`, keeps the record
   comparable with `==`. *Alternative:* store the raw value, rejected for that reason.
3. **Put back in queue = rerun of the last failed step, launched at once.** The console has no
   queue-without-launch: `consoleRerun` writes the grant and launches `mnemo run --resume` detached;
   `consoleResumeLaunch` refuses a failed run. The page states this next to the button
   (`RunControl.requeueSemantics`). *Alternative:* a new `requeue` route that leaves the run
   `stopped` by `queued` for an orchestrator, rejected for this change: it needs a new use case and
   would duplicate what the rerun route already does; it can be added later behind the same button.
4. **The name is the page's one name.** Both reruns use `model.proposal.by`, the name the start,
   the answers and the delivery approval already use, and show an input bound to it beside the
   control. *Alternative:* a separate name field per control, rejected as a second identity.
5. **Queued is a display status.** `Status.ofRun status stoppedBy` maps `stopped` + `queued` (and a
   status `queued`) to `queued`; the list's badge, count and filter read it. The run object is
   unchanged and the console keeps its status words.
6. **Trace link is the console page.** `page` is a path relative to the origin the page is served
   from (the console serves the Studio under `/studio/`), opened with `target="_blank"` and
   `rel="noopener noreferrer"`. Without `page` the panel says "not available" rather than guessing a
   URL.

## Risks / Trade-offs

- [A success re-reads the graph, which resets the zoom] → the graph route is cheap and the spec of
  the issue asks for it; the board statuses come from `/api/runs/<run>` anyway.
- [The step-run fixture with `page` and `trace` is provisional until `poc-graphos`
  `console-step-run-links` is merged] → `.scripts/mnemo-fixture-check.sh` marks it provisional and
  byte-compares it when a checkout is given; the decoder treats both fields as optional.
- [The rerun is answered from the configured space of the console's write environment] → a refusal
  of a run of another space is shown as the console's reason; no request is retried.

## Migration Plan

No stored state. Rollback is a revert; an older console simply shows no trace link.
