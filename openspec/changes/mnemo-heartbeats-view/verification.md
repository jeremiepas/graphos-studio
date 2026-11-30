# verification

Verification of `mnemo-heartbeats-view`. Every build and test runs through
`devenv shell`. No test reaches a console; the answers come from the fixtures.
The date and the command go with every measurement.

## 1.1 The pinned console and the console-orchestrators change

**Read on 2026-11-30.** The dev stack pins the Mnemo console at
`jeremiepas/poc-graphos` rev `d5d7b6e3cb66e46b8cc52d854cdd00e083b36cbe`
(`dev-stack/pins.json`, `devenv.nix`).

What the pinned console serves under `/api` is the read the Mnemo page already
uses (`src/Mnemo/App.elm`):

```
GET  /api/session
GET  /api/runs
GET  /api/runs/<run>
GET  /api/runs/<run>/graph
GET  /api/step-runs/<step-run>
GET  /api/orchestrator
POST /api/session/space
```

It does **not** serve `GET /api/orchestrators`, and it serves no
`POST /api/orchestrators/<name>/start|stop|beat`. A page opened against the
pinned console therefore says "not served" for the Heartbeats view, exactly as
the scenario *A console without the route* requires.

`mnemo/test/fixtures/console-api/` **does not exist** at the pinned revision
(`gh api repos/jeremiepas/poc-graphos/contents/mnemo/test/fixtures/console-api?ref=d5d7b6e3`
returns `404`). The directory exists on `main`, where it holds the per-space
`orchestrator.json` and the control answers, but no `orchestrators` (plural)
answer and no start/stop/beat answer.

`console-orchestrators` is **not applied** in `poc-graphos`: there is no open
or merged pull request with that name
(`gh search prs console-orchestrators --repo jeremiepas/poc-graphos --state open`
and `--state closed --merged` both return nothing).

**Consequence.** The view is built and tested against the hand-written
fixtures in `tests/Mnemo/fixtures/provisional/`, which are written from the
contract text of `proposal.md`, `design.md` and the two specs. Group 9 of
`tasks.md` moves those fixtures to the emitted ones only when `console-orchestrators`
is applied and the Mnemo pin moves; until then it is a blocked step, and
`devenv tasks run studio:ci` prints the name of every file under
`provisional/` so no hand-written shape is taken for a measured one.

## 1.2 The provisional fixtures

One `GET /api/orchestrators` answer with one live and one dead orchestrator on
two spaces, each with its last heartbeat, its sequence, its held / launched /
left-to-a-person, its causes, its restarts, its last exit and the path of its
log, plus a list of the run processes each holds now; the answer of start, stop
and beat for `200`, and of `401`, `403`, `409`, `422`. They are
`tests/Mnemo/fixtures/provisional/orchestrators-list/` and
`tests/Mnemo/fixtures/provisional/writes/`.

**Checked on 2026-11-30 with `bash .scripts/provisional-fixtures.sh`.** On
`main`, and on this branch before the new files were written, the script prints
`No provisional Mnemo fixture is added by this branch.` It names the
orchestrator list and write fixtures on this branch, and `devenv tasks run
studio:ci` runs it (`devenv.nix`). It only prints, and never fails the build.

## 1.3 Baseline of the hypothesis

Not recorded: the hypothesis is a design hypothesis ("a person keeps a hand on
the whole console instead of one space"), not a measured result, and the read
baseline it asks for needs a console that serves the route. It is the work of
task 1.3, blocked with the rest of the view until the console serves it.

## 2. The decoders

**Tested on 2026-11-30 with `elm-test`.** Every provisional fixture decodes,
and a renamed field fails the decoder.

## 3-8. The view, the table, the writes, the failure, the design system

Each requirement is met by a test in `tests/Mnemo/` and shown green there.

## 9. The live check

**Blocked.** Group 9 moves the provisional fixtures to the emitted ones and
drives the view by keyboard against a console that serves several spaces. It
waits for `console-orchestrators` in `poc-graphos` and the Mnemo pin of the dev
stack, both absent on 2026-11-30.
