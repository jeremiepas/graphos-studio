## Context

See `proposal.md`, Why. What shapes the design:

- **The page that exists.** The Mnemo page is one Elm entry (`src/Mnemo/Main.elm`, built to
  `public/mnemo/`), with `Api.elm` (reads, and the writes the console offers: the space selection,
  the writes of `mnemo-decisions`, the writes of `mnemo-space-workflow`), `Decode.elm`, `App.elm`
  (the model and the messages), and tests against fixtures in `tests/Mnemo/fixtures/`. It reads
  `/api/session`, `/api/runs`, `/api/runs/<run>`, `/api/runs/<run>/graph`, `/api/step-runs/<step-run>`,
  `/api/orchestrator`, plus the writes `POST /api/session/space`. It polls at the interval the
  session names, and keeps the last data it showed when a poll fails. The review of its run reported
  140 passing tests at commit `e743f4c` (not measured again here).
- **The route that this change needs**, in the companion change `console-orchestrators` of
  `poc-graphos`: `GET /api/orchestrators` (one card per configured orchestrator, across the spaces
  the console serves), and `POST /api/orchestrators/<name>/start|stop|beat`, each with the session's
  `X-CSRF-Token` and `by`. The view is built and tested against fixtures of that contract; its live
  check waits for the change to be applied and for the Mnemo pin of the dev stack to move.
- **The per-space panel that stays.** `mnemo-orchestrator-view` reads `/api/orchestrator` (the
  orchestrator of the selected space) and stays. The Heartbeats view does not reuse its read: it
  reads the one route `console-orchestrators` adds, and the two views share only the design system,
  the poll and the write model.
- **Rules the page must not weaken.** The design system, the keyboard, a text for every status, the
  stale/error-and-retry notice, the "never says more than the console said" rule, and the "no colour
  literal outside `Studio.DesignSystem.Tokens.elm`" rule.

## Goals / Non-Goals

**Goals:**

- The Heartbeats view shows, on the Mnemo entry, every configured orchestrator and every run process
  it holds, across all the spaces the console serves, on one page.
- An age is shown as an age and never changes a state; a dead or never-started orchestrator is shown,
  never hidden.
- Start, Stop and Beat now are offered by the orchestrator's state, shown only when the console
  allows, and never shown as done before the console said so.
- The view reads `/api/orchestrators` and never controls the orchestrator, except for the three
  writes it offers, each through the console's session and write header.

**Non-Goals:**

- The console routes and commands (the reads of `console-orchestrators`, the start, stop and beat
  commands); they are Mnemo's, in `poc-graphos`.
- The per-space Orchestrator panel (`mnemo-orchestrator-view`); it stays, and the Heartbeats view is
  a separate page.
- Who a person is: the author of a beat request is typed, as everywhere on the page.
- A schedule of beats, or a way to start an orchestrator with arguments.
- Removing the per-space panel, or reading the log file of an orchestrator (only its path is shown,
  as copyable text).

## Decisions

### 1. A view of the Mnemo entry, not a third entry

The Heartbeats view is a view of `src/Mnemo/Main.elm`, beside the runs and the per-space panel. The
same session, the same poll, the same space selection, and the same write model as the rest of the
page, so a Start, a Stop and a Beat cost the page nothing it does not already pay, and a `401` on the
Heartbeats view is the same message as on the runs.

| Alternative | Why not |
|---|---|
| A third entry (`public/heartbeats/`) | A second session and space handling, and a `401` on the view that is not the page's `401`. |
| One page per space | The point is one page for every space the console serves; per space it would look like the panel of `mnemo-orchestrator-view`. |

### 2. One read: `GET /api/orchestrators`, not the per-space route

The Heartbeats view reads the single route `console-orchestrators` adds. It returns every configured
orchestrator, so the view needs one request per poll and decides which space each orchestrator is on
from the answer. A per-space read of `/api/orchestrator` would need one request per space and a
second place that decides what "configured" means.

| Alternative | Why not |
|---|---|
| Read `/api/orchestrator` per space | One request per space per poll, and the page would decide which spaces and orchestrators to show, where the console decides now. |
| One read per configured orchestrator | `N` requests per poll for `N` orchestrators; `GET /api/orchestrators` is one. |

### 3. An orchestrator is shown, never hidden, even when it is dead

An orchestrator has one of: live, dead (ran, not now), or never started. The view shows each as the
console reports it, and a summary of how many are live. A dead or a never-started orchestrator is
shown in the list with no state hidden, so a space that no orchestrator serves is visible, not lost
behind the space selection.

| Alternative | Why not |
|---|---|
| Hide not-live orchestrators behind the summary | A dead orchestrator, or a space none serves, would be invisible; the point is one page for the whole console. |
| Merge a dead orchestrator into the summary | The summary says how many are live; a dead orchestrator is still an orchestrator the console configured. |

### 4. The age is shown and never changes the state

The last heartbeat is shown as a time and an age. The page shows the age as given and changes no
state: an orchestrator that is live stays live whether its last heartbeat is three minutes or three
hours old. A failed poll marks the last state stale with the time it was read; the age shown does not
decide whether the orchestrator moved.

| Alternative | Why not |
|---|---|
| Recompute "live" from the age (e.g. dead after one minute) | The page would decide what the console reports, and would show a live orchestrator as dead the day the console is slow. |

### 5. The held runs are a table of what the orchestrators now hold

The view reads the run processes the orchestrators hold now, one row per run, each row selecting its
run in the runs view of its space. The table is a second read of `GET /api/orchestrators`; it shows
no run a held process does not carry, and a poll that fails keeps the last table marked stale.

| Alternative | Why not |
|---|---|
| List the held runs from `/api/runs` | `/api/runs` lists the runs of a space, not the processes the orchestrator holds now; a held process is a run the orchestrator is moving, shown with the reason. |
| One table per orchestrator | A single table, with the space on every row, is what the view asks for and is one read. |

### 6. A write is never optimistic

The model keeps, per control, one of: waiting, sending, recorded (with what the console said),
refused (with the console's decision), failed (no answer). The control is disabled while it is
posted, so one click sends one write. The view changes only when the answer arrives. Start is shown
only when the orchestrator is not live; Stop and Beat now only when it is, so a control the console
does not offer is never shown.

| Alternative | Why not |
|---|---|
| Mark an orchestrator live at the click, undo on failure | Starting an orchestrator can launch a run. Showing "live" for a second and then "the console refused it" is the confusion this view must not create. |
| Offer every write for every orchestrator | Start is for a dead orchestrator, Stop and Beat now for a live one; a wrong control would let a person act on what the console would refuse. |

### 7. The fixtures are the contract, and say when they are provisional

The decoders are tested against files in `tests/Mnemo/fixtures/`: one `GET /api/orchestrators` answer
with a live and a dead orchestrator on two spaces, and the answer of each write for each status.
They are copied from `poc-graphos` origin/main `mnemo/test/fixtures/console-api` when Mnemo emits
them. Before that they are written here from the text of the contract, in a folder named
`provisional/`, and a new step of `studio:ci` prints the name of every file in it, so nobody takes a
hand-written shape for a measured one.

| Alternative | Why not |
|---|---|
| Wait for the API before proposing the view | `mnemo-workbench`, `mnemo-decisions` and `mnemo-space-workflow` were built the same way, against fixtures of unapplied changes; the wait would only move the work. |
| Fixtures written here with no mark | A decoder that passes its test and fails on the real console is the cost of that. |

### 8. One poll, one more request

The orchestrators and the held runs are read at the session's interval, with the runs, plus the one
write per control. An answer whose `digest` did not change replaces nothing, so an open control is
not redrawn under the person's hands.

| Alternative | Why not |
|---|---|
| Poll the orchestrators only when the view is open | The summary of how many are live must be right on the header, wherever the view is. |
| Push from the console | The console has no push; the poll interval is two seconds. |

## Risks / Trade-offs

- **[The console route `console-orchestrators` is never applied]** → Groups 1 to 8 are built and
  tested on fixtures; group 10 (the live check) says it is blocked. The view hides the list and says
  the console does not serve the orchestrators until the change is applied.
- **[The real shapes differ from the provisional fixtures]** → The provisional folder is printed by
  the CI, and task 10.1 replaces every file before the live check and checks that it is empty.
- **[A write that changes the console before the console said]** → The model is never optimistic:
  Start, Stop and Beat now show the console's record, never the write before the answer.
- **[A Start that launches an unexpected run]** → The page sends one write per click and shows no
  confirmation, as the console does; starting an orchestrator can launch a run, and the console's own
  rule holds.
- **[A page that hides a dead orchestrator]** → The list shows a dead or never-started orchestrator,
  and a summary that counts only the live ones.
- **[A held run whose run does not exist]** → A row that selects a run that the runs view no longer
  shows is shown as the console gave it; the run is not fetched for every row.

## Migration Plan

The view is additive. It is merged with its tests; the Mnemo pin of the dev stack moves when
`console-orchestrators` is applied in `poc-graphos`, and the live check of group 10 runs then.
Until then the built page meets a console without `/api/orchestrators` and hides the list. Rollback
is a revert of the merge: the page writes nothing the console does not record itself.

## Open Questions

None. **Resolved on 2026-11-30:** the summary counts the number live of the number configured, and
the total counts every orchestrator the console lists, including the dead ones. A person therefore
sees how many of the configured orchestrators are moving, and a dead orchestrator still counts in the
denominator instead of disappearing from it. The scenario *Several spaces, several orchestrators* of
`mnemo-heartbeats-view` verifies the one-of-two summary, and `tests/Mnemo/HeartbeatsTest.elm` tests a
one-card list whose only orchestrator is dead as `0 live of 1`.
