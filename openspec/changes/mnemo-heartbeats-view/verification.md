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

**Tested on 2026-11-30 with `elm-test` (252 tests at the end of the change, all
passing).** Every
provisional fixture decodes: the live-and-dead list, the empty list, the three
`200` answers (start, stop, beat) and the four refusals (`401`, `403`, `409`,
`422`). A renamed `live` field of a card, and a renamed `recorded` field of a
write answer, fail the decoder. No new Elm dependency was needed: the card is
decoded in three groups of fields with `Json.Decode.map3`/`map4`/`map6`/`map8`, so
`elm.json` is unchanged.

## 3-8. The view, the table, the writes, the failure, the design system

**Measured on 2026-11-30 with `elm-test` (252 tests, all passing) and
`elm-review` (no errors).** `tests/Mnemo/HeartbeatsTest.elm` drives the states
from the provisional fixtures; `tests/Mnemo/AppTest.elm` covers the page-wide
failure rules.

- **The orchestrator list (3).** The summary is `1 live of 2`, `0 live of 0`,
  and `0 live of 1` when the only orchestrator is dead. Live, dead and
  never-started cards have a text (`Live`, `Not live (dead)`, `Never started`).
  The age is `3 minutes old` and then `1 hour old` without the card leaving
  `Live`. An unchanged `digest` leaves the model untouched. A `404` says the
  console does not serve the orchestrators and shows no card and no summary; a
  failed poll keeps the last list as stale with the time it was read and a
  retry; an empty list says no orchestrator is configured and the header says
  `0 live of 0`.
- **The held-run table (4).** Both held rows are listed across two spaces with
  run, workflow, space, pid, host, since and what; no held process means no row;
  a row selects its run (`SelectHeldRun`); a row on another space changes the
  console space and then selects the run.
- **The writes (5).** `Api.orchestratorWrite` is tested as a value:
  `POST /api/orchestrators/console/start`, `X-CSRF-Token` and `by`, plus the
  stop and beat routes. The control waits, is sending after one click, is not
  sent twice, records a `200` card, shows a refusal without changing the card,
  shows a failure with no answer and offers the control again, and a `401`
  shows the session expired with the last card behind it. Start is offered only
  for a not-live card the console lists, Stop and Beat now only for a live card.
  A control the console does not list is not shown. The view shows the
  console's origin (`window.location.origin`, passed to the entry as a flag)
  beside the `by` field, and a test asserts it; the page sends no credential
  and never asks for an origin.
- **The API fails (6).** `Api.writes` lists every non-GET request the page can
  send, and the page test compares it to the four documented writes. A `403`
  and a `409` keep the last state and show the decision. A first read of the
  orchestrators that fails claims no earlier state; the existing `/api/runs`
  first-read test still passes.
- **The design system (7).** The view uses `Studio.DesignSystem.Components`
  (`panel`, `badge`, `btn`, `field`, `textInput`, `emptyState`) and the token
  stylesheet. The card, the held row and the controls have `tabindex`, a role
  and a label; a simulated click on Start sends `StartOrchestrator`. The token
  lint finds no hex colour in `src/Mnemo`:
  `grep -rnE '#[0-9a-fA-F]{6}' src/Mnemo --include='*.elm'` printed nothing.
- **The summary question (8).** The design decision is recorded in
  `design.md`; the one-of-two and zero-of-one tests are above.

## 9. The live check

**Blocked on 2026-11-30.** `console-orchestrators` is not applied in
`poc-graphos`, and the Mnemo pin of the dev stack has not moved (section 1.1).
Group 9 replaces the provisional fixtures with the emitted ones and drives the
view by keyboard against a console that serves several spaces. It runs when the
companion change is merged and the pin moves; nothing here can tick it early
without inventing the emitted shapes.
