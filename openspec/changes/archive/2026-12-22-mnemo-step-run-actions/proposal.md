## Why

The run graph of the Mnemo page shows what a step did, but not how to look closer or act on it.
Four issues ask for the missing pieces, all on the same panel and the same run:

- **#21** A clicked node shows key, status, attempt, tokens and reason. The step run's `output` is
  decoded only when it is a JSON string (an object output is dropped), so the model's answer is
  never shown, and nothing links to the console page that shows the model calls (the trace).
- **#25** A failed node offers no action; restarting it needs `mnemo rerun` in a terminal, although
  the console serves `POST /api/runs/<run>/rerun` with `step`.
- **#26** A failed run offers no action either; the same route with `"last_failed": true` reruns its
  last failed step.
- **#27** A run stopped by `queued` (status `stopped`, `stopped_by: "queued"`) is only reachable
  under **all**: the filter offers all, running, waiting, failed and passed.

`mnemo-run-controls` (0/11) and `mnemo-node-view` (0/21) plan a wider set of controls (pause,
resume, stop, an action rail, the process line). This change takes the two reruns, the output and
the trace link out of that plan, against the routes the console serves today plus the `page` and
`trace` fields of `poc-graphos` `console-step-run-links`; the rest stays with those changes.

## What Changes

- **Step run panel: output and trace link (#21).** The panel shows the step run's `output`,
  pretty-printed when it is JSON, in a scrollable block with a copy action, or says that the step
  run recorded no output. It shows a **Trace** link to the console's step-run page (`page`), opened
  in a new tab (`target="_blank"`, `rel="noopener noreferrer"`), with what the trace holds (mode,
  model calls, whether content is recorded); without a `page` or a trace, it says the trace is not
  available instead of showing a link.
- **Rerun step (#25).** A failed or passed step run of a run that is not cancelled and not held by a
  process offers **Rerun step**: it posts `POST /api/runs/<run>/rerun` `{"by", "step", "note"?}`
  with the session's `X-CSRF-Token`. A step that never ran, runs, or waits for a person offers
  nothing; a cancelled or held run shows the control disabled with the reason.
- **Put back in queue (#26).** A failed run offers **Put back in queue** in the graph header. The
  semantics are those of the existing route, stated on the page: it posts the same route with
  `"last_failed": true`, which reopens the last failed step and the steps after it **and launches
  the run at once**; it does not leave the run waiting for a worker. The launch's pid and log are
  shown as for a start.
- **One write rule for both.** `by` is required (the same name as the other writes of the page),
  the note is optional, the control is disabled while the request is in flight, a refusal shows
  the console's reason inline and changes nothing, and a success re-reads the run, the graph, the
  run list and the step run from the console (no optimistic update).
- **Queued filter (#27).** The filter offers `queued (n)` for the runs stopped by `queued`; their
  badge reads `queued` with the warning tone. The filter stays client-side.

## Capabilities

### New Capabilities

- `mnemo-step-run-actions`: the step run's output and trace link, the step rerun and the run
  requeue, and the write rule they share.

### Modified Capabilities

- `mnemo-workbench`: the run list filter gains `queued`; the graph's node panel is no longer the
  whole of what a node shows (it points to the new capability for the output, the link and the
  rerun).

## Impact

- `src/Mnemo/Decode.elm` (`Run` gains `stoppedBy` and `held`; `StepRunDetail` gains the rendered
  output, `page` and `trace`), `src/Mnemo/Api.elm` (one write), `src/Mnemo/State.elm`,
  `src/Mnemo/GraphView.elm`, `src/Mnemo/RunList.elm`, `src/Mnemo/Status.elm`, a new
  `src/Mnemo/RunControl.elm` (the pure rules), the tests and the fixtures copied from `poc-graphos`.
- Depends on `poc-graphos` `console-step-run-links` for `page` and `trace`; with an older console
  the link reads "not available" and everything else works.
- Format.pullRequest and the thread texts keep reading `output` as before.
