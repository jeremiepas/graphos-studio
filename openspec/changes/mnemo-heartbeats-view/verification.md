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

**Read on 2026-11-30T17:44:10Z**, read-only, against the memory graph (Neo4j,
the `Orchestrator` label). The query was:

```cypher
MATCH (o:Orchestrator)
WHERE o.key CONTAINS '|heartbeat'
RETURN o.space AS space, o.at AS at, o.sequence AS sequence,
       o.held AS held, o.left_to_person AS left_to_person
ORDER BY at DESC
```

It returned five spaces carrying an orchestrator heartbeat:

| space | last heartbeat | sequence | held | left to a person | live at the read |
|---|---|---|---|---|---|
| `homelab` | 2026-11-30T17:44:08Z | 899 | 0 | 5 | yes |
| `graphos` | 2026-11-30T17:44:06Z | 933 | 0 | 6 | yes |
| `graphos-studio` | 2026-11-30T17:43:59Z | 1720 | 5 | 0 | yes |
| `console` | 2026-11-30T17:43:44Z | 1167 | 1 | 17 | yes |
| `orchestrator-view-check` | 2026-11-26T22:25:08Z | 1 | 0 | 0 | no |

The console's four served spaces in the dev stack (`console`, `graphos-studio`,
`graphos`, `homelab`) each had a live orchestrator at the read: **4 live of 4
served spaces**. The fifth heartbeat is the recorded test space of
`mnemo-orchestrator-view`, last written on 2026-11-26; it is dead, and this is
the kind of not-live orchestrator the Heartbeats view must show rather than
hide. The figures are a baseline only: the hypothesis is that a person who sees
all spaces on one page keeps a hand on the whole console, and it is not measured
by this task.

## 2. The decoders

**Tested on 2026-11-30 with `elm-test` (198 tests, all passing).** Every
provisional fixture decodes: the live-and-dead list, the empty list, the three
`200` answers (start, stop, beat) and the four refusals (`401`, `403`, `409`,
`422`). A renamed `live` field of a card, and a renamed `recorded` field of a
write answer, fail the decoder. No new Elm dependency was needed: the card is
decoded in three groups of fields with `Json.Decode.map3`/`map4`/`map6`/`map8`, so
`elm.json` is unchanged.

## 3-8. The view, the table, the writes, the failure, the design system

Each requirement is met by a test in `tests/Mnemo/` and shown green there.

## 9. The live check

**Blocked.** Group 9 moves the provisional fixtures to the emitted ones and
drives the view by keyboard against a console that serves several spaces. It
waits for `console-orchestrators` in `poc-graphos` and the Mnemo pin of the dev
stack, both absent on 2026-11-30.
