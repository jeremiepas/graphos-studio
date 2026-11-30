## Why

The Mnemo page of the Studio already shows, for the selected space, the runs and their graph
(`mnemo-workbench`), what an orchestrator is doing to that space (`mnemo-orchestrator-view`) and what
waits for a person (`mnemo-decisions`). It can never say how many of its spaces are actually moving,
because each view is tied to one space and its orchestrator.

- **One space at a time.** The orchestrator panel of the Mnemo page, and the console it reads, are
  per space: a person selects a space, and only that space's orchestrator is shown. Measured on
  2026-11-27 in `graphos-studio`, the console serves four spaces, each with an orchestrator, and a
  person could see only one of them open.
- **A console that serves the route does not yet let the page act.** `console-orchestrators`, the
  companion change of `poc-graphos`, adds `GET /api/orchestrators` (one card per configured
  orchestrator) and `POST /api/orchestrators/<name>/start|stop|beat`. The page is built and tested
  against fixtures of that contract; its live check waits for the change to be applied.
- **A dead or a never-started orchestrator is easy to miss.** A space that no orchestrator serves, or
  one whose orchestrator has not run, shows nothing today: it is hidden behind the space selection.

**The hypothesis, not a result:** a person who, on one page, sees every orchestrator and every run
process across all the spaces the console serves, starts or stops one and asks for a heartbeat beside
it, keeps a hand on the whole console instead of one space. The number of live spaces is not
measured today; task 1.3 records a baseline before any code.

## What Changes

- **A Heartbeats view across all served spaces.** The page lists every configured orchestrator of the
  console, one card or row per one, with its name, space, directory, workflows, whether it is live,
  its pid and host, its last heartbeat (time and an age that never changes the state), its sequence,
  what it holds, launched or left to a person, its causes, its restarts, its last exit, and the path
  of its log as copyable text. The page header shows a one-line summary, the number live of the
  number configured. A dead or a never-started orchestrator is shown as such, never hidden.
- **A table of the runs currently held.** The view lists every run process an orchestrator holds now:
  its run, workflow, space, pid, host, since and what. Each row selects its run in the runs view of
  its space. A failed poll keeps the last state marked stale with a retry; a console that does not
  serve the route (`404`) says "not served".
- **Start, Stop and Beat now, from the view.** Each orchestrator offers Start, Stop and Beat now,
  posted to `POST /api/orchestrators/<name>/start|stop|beat` with the session's `X-CSRF-Token` and
  `by`, shown only when its state allows, and showing what the console answered, never an action as
  done before the console said so.
- **The per-space Orchestrator panel stays.** `mnemo-orchestrator-view`, the panel for the selected
  space, is not changed: it is shown as the Heartbeats view is, and keeps its state and its text.

Not in this change: the console routes and the commands they carry (`console-orchestrators`, in
`poc-graphos`); who a person is (the author of a beat request is typed, as everywhere on the page);
a schedule of beats; and removing the per-space panel.

## Capabilities

### New Capabilities

- `mnemo-heartbeats-view`: the Heartbeats view of the Studio page: every configured orchestrator and
  every run process it holds, across all the spaces the console serves, on one page, with a Start,
  Stop and Beat now for each and a summary of how many are live.

### Modified Capabilities

- `mnemo-workbench`: the requirement *The page stays usable when the API fails* listed one write, the
  space selection. It now lists the writes of `mnemo-heartbeats-view` as well: a Start, a Stop and a
  Beat now of an orchestrator.

## Impact

- **Code**: `src/Mnemo/**` (a module for the Heartbeats view and its control writes; `Api.elm`,
  `Decode.elm` and `App.elm` gain the orchestrators and the held runs, and the start, stop and beat
  writes), `tests/Mnemo/**` (fixtures and tests), `README.md` (the view and what it writes). No new
  Elm dependency is expected; task 2.1 confirms it.
- **Depends on `console-orchestrators`** in `poc-graphos` for `GET /api/orchestrators` and the JSON
  answers of `POST /api/orchestrators/<name>/start|stop|beat`. The view is built and tested against
  fixtures of that contract, copied from `poc-graphos` origin/main `mnemo/test/fixtures/console-api`
  once the change is merged; its live check waits for it.
- **Security.** The start, stop and beat are the first consequential writes for a configured
  orchestrator from the Studio: starting one can launch a run, and stopping one can leave a held run
  unmoved. The page uses the console's own origin, session cookie and write header, sends no
  credential, and never shows an action as done before the console said so.
- No new store, port or origin. The graph Studio is not changed.
