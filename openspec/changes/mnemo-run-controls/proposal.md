## Why

The Mnemo page shows a run's graph, and clicking a node shows its step run's status, attempt and
token use. A person who sees a node fail, or pass with a result they do not want, has to leave the
page for a terminal: `mnemo retry`, `mnemo run --resume`, `mnemo cancel`, and there is no way at all
to see what the node's program printed. On 2026-11-28 the person asked for buttons to rerun a node,
to pause or stop a run, and to rerun from the last failed node, and for the log of a node in the
view.

The rerun buttons of `mnemo-space-workflow` are hidden: they were written against a provisional
contract (`tests/Mnemo/fixtures/provisional/rerun-run/`) that no console serves. Two mnemo changes
in `poc-graphos` supply what was missing: `step-run-log` (the tail of a command or delegate step's
output on `/api/step-runs/<step-run>`) and `run-pause-rerun` (`POST /api/runs/<run>/pause`,
`/rerun`, `/resume`, `/cancel`, which answer at once and launch the work). This change puts them on
the page.

## What Changes

- **The node panel shows the log.** When a node's step run is shown, the panel adds its `output`,
  its `reason`, and its `log` (standard output and standard error, each marked when cut), or says
  the step run has no log, or that it was pruned.
- **The node panel can rerun the node.** A finished node (passed or failed) offers *Rerun from
  here*, which posts `/api/runs/<run>/rerun` with the step, after the page shows which steps the
  rerun reopens (the node and every node after it in the graph).
- **The run offers its controls.** The run header offers *Pause* for a working run, *Resume* for a
  stopped or paused one, *Rerun last failure* when a step run failed, and *Stop* (cancel, with a
  confirmation and a reason) for a run that is not final. Each control is shown only when the
  run's status allows it.
- **The run shows its process.** From the `process` field mnemo's `run-process-holder` added to
  `/api/runs` and `/api/runs/<run>`, the run header and the run's row show *held by pid <pid> on
  <host> since <time> (<what>)*, *held by a process that has not written its record*, or, for an
  `abandoned` run, that no process holds it, with *Resume* and *Stop* offered. A finished run shows
  no process.
- **What the console says is what the page shows.** A control posts with the session's CSRF
  header and the person's name, shows "sent" until the console answers, then the run the console
  returned (status, `stopped_by`, and the launch's pid when there is one); a `409` shows the
  console's reason and keeps the last state; the page never shows a control as done before the
  console said so.
- **Fixtures from mnemo.** The step-run log, the run's `process` (`runs.json` and the held-run fixture `run-held.json` that `run-pause-rerun`
  adds), the four control routes and their refusals are decoded
  from fixtures copied byte for byte from `poc-graphos` `mnemo/test/fixtures/console-api/` once
  `step-run-log` and `run-pause-rerun` are merged. The provisional rerun fixtures are removed and
  the run rerun of `mnemo-space-workflow` uses `/api/runs/<run>/rerun`.

Not in this change: the orchestrator rerun of `mnemo-space-workflow` (no mnemo route yet); killing a
process; editing a run's parameters; live streaming of a log.

## Capabilities

### New Capabilities

- `mnemo-run-controls`: the node panel's log and rerun, the run's process (pid, host, since, what, or abandoned), the run's pause, resume, rerun of the
  last failure and stop, how each control is shown, sent and confirmed, and the fixtures it is tested
  against.

### Modified Capabilities

None. The graph stays read-only (*The graph of a run is drawn read-only from its route* is unchanged
and is being modified by `mnemo-runs-tolerant-decode`); the controls are buttons beside it.

## Impact

- `src/Mnemo/Api.elm` (four POSTs, the step-run log), `src/Mnemo/Decode.elm` (log, run answer,
  launch), `src/Mnemo/App.elm` (node panel, run header, confirmations), `src/Mnemo/View/*`,
  `tests/Mnemo/` (decoder and app tests), `tests/Mnemo/fixtures/` (copied from mnemo; provisional
  rerun fixtures removed), README.
- Depends on `poc-graphos` `step-run-log` and `run-pause-rerun` being merged; the run of this change
  starts after both.

**Measurement.** Measured on 2026-11-28: the node panel decodes `status`, `attempt`, `card_tokens`
and `prompt_tokens` of `/api/step-runs/<step-run>` and ignores `output`, `reason` and `card`; the
rerun buttons are hidden because `POST /api/runs/<run>/rerun` answers `404` on mnemo `main`
`be8dc7b`. Hypothesis: with the log and the controls on the page, a failed node is understood and
rerun without a terminal.
