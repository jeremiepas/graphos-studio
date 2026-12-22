## Why

The runs page lists runs, and *New run* lists the startable workflows, but nothing shows which workflows
were never started: a planned `hlib-build-*`, a generated `dev-<change>`, an OpenSpec change whose workflow
is ready. To find them a person compares `mnemo/workflows/` with the run list by hand (graphos-studio #53).
poc-graphos #119 (`console-workflow-backlog`) added `GET /api/workflows/backlog` (every startable workflow
with its run counts, last run, source, prerequisites and `blocked`) and a queued start of `POST /api/runs`
(`"queue": true`). The studio has no view of either.

## What Changes

- **A Backlog entry** next to *Runs*, *Deliveries*, *To approve* and *Configuration* in the Mnemo page,
  with the number of workflows never started (`counts.never_started`) in its label, read on every poll so
  it shows whichever view is open.
- **A list of the space's workflows with three filters**: never started (the default), never started plus
  those whose runs were all cancelled, and all of them. Sorted unblocked first, then oldest `created`.
- **One card per workflow**: name, description, the change it was generated for, its source path and
  creation date (muted when the console did not find them), its run counts by status, its last run as a
  link that opens the run in the Runs view, its prerequisites with their pass state, a "blocked by X (last
  run Y)" reason, and the workflows that queue it.
- **Start and Queue** on each card, through the one write the New proposal panel already uses,
  `POST /api/runs` with the session's `X-CSRF-Token`, the shared *Your name* field and one field per
  declared parameter. Queue adds `"queue": true`. Both are disabled, with the reason, when the console says
  the workflow is not available, when a prerequisite has not passed, when the name or a parameter is blank
  or while a write is in flight. The `202`, `409` and `400` answers are shown on the card, and the list is
  read again.
- A console without the route (`404`) is shown as "this console does not offer the backlog yet".

## Capabilities

### New Capabilities

- `mnemo-backlog`: the Backlog view of the Mnemo page.

### Modified Capabilities

None.

## Impact

- New `Mnemo.BacklogData` (shapes, decoder, filters, order), `Mnemo.Backlog` (state), `Mnemo.BacklogView`;
  `Mnemo.Api` (`getBacklog`, `startFromBacklog`, `queueBody`), `Mnemo.State`, `Mnemo.RunList`, `Mnemo.App`,
  `Tokens` (card rules).
- A byte copy of poc-graphos `workflow-backlog.json` under `tests/Mnemo/fixtures/console-backlog/`,
  embedded in `Fixtures.elm` and listed in `.scripts/fixture-drift-check.sh`; `start-malformed.json`
  refreshed from poc-graphos (its message now names the optional `queue` key).
- Needs a console built from poc-graphos #119 or later; an older one answers `404` and the page says so.
