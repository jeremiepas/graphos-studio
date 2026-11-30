# Verification

Each figure carries its date, its command and the space it was read in. The live checks (group 8)
wait for `console-start-run` in `poc-graphos` and for the Mnemo pin of the dev stack to move.

## 1.1 The pinned Mnemo, its `/api` routes and its writes

Read on 2026-11-30 from `dev-stack/pins.json` (`mnemo.rev`
`d5d7b6e3cb66e46b8cc52d854cdd00e083b36cbe`, version `0.1.0.0`) and from
`poc-graphos` at that revision, `mnemo/src/Mnemo/Infrastructure/Console.hs`.

- `GET /api/runs` — the runs of the session's space (`Console.hs:276`).
- `GET /api/runs/<run>` — one run's board (`Console.hs:277`).
- `GET /api/attention` — the attention list (`Console.hs:278`).
- Writes: `POST /inbox/<step-run>/approve` (`Console.hs:520`),
  `POST /inbox/<step-run>/answer` (`Console.hs:525`), and
  `POST /runs/<run>/resume|retry|cancel` (`Console.hs:540`, `548`, `558`). Each needs the session
  and its write header; the answer and approve routes read a URL-encoded form body.

The pinned console serves neither `GET /api/workflows` nor `POST /api/runs`. Those are
`console-start-run`'s routes (`poc-graphos`, branch `console-start-run-s1`, not on `origin/main` on
2026-11-30); the answer and approve writes are `mnemo-decisions`'s, and the pinned console already
serves them on its inbox paths.

`mnemo/test/fixtures/console-api/` exists on `poc-graphos` origin/main (`session.json`, `runs.json`,
`run.json`, `step-run.json`, `inbox.json`, `history.json`, `attention.json`, `run-graph.json`,
`proposal.json`, the `control-*.json` files and a README). It holds no `workflows.json` and no
`start*.json` there. The branch `console-start-run-s1` adds `workflows.json`, `start.json` and the
eight `start-*.json` refusals; those are the files copied for 1.2.

## 1.2 The copied fixtures

Copied byte for byte from `poc-graphos` `mnemo/test/fixtures/console-api/` into
`tests/Mnemo/fixtures/`:

| Copied file | Source | State on 2026-11-30 |
| --- | --- | --- |
| `workflows.json` | `console-start-run-s1` | provisional (not on origin/main) |
| `start.json` | `console-start-run-s1` | provisional |
| `start-busy.json` | `console-start-run-s1` | provisional |
| `start-launch-failed.json` | `console-start-run-s1` | provisional |
| `start-live-run.json` | `console-start-run-s1` | provisional |
| `start-malformed.json` | `console-start-run-s1` | provisional |
| `start-no-csrf.json` | `console-start-run-s1` | provisional |
| `start-not-imported.json` | `console-start-run-s1` | provisional |
| `start-not-startable.json` | `console-start-run-s1` | provisional |
| `start-parameter-missing.json` | `console-start-run-s1` | provisional |
| `inbox.json` | `origin/main` | merged |

`tests/Mnemo/fixtures/provisional/step-run-proposal.json` is written here, because the console does
not serve a step-run output that names a file yet; it is marked `written-here` by the check.
`./.scripts/mnemo-fixture-check.sh` prints every copied file, its SHA-256 and whether it is
provisional; `studio:ci` runs it. With a `poc-graphos` checkout in `POC_GRAPHOS_DIR` it also compares
each copy with its source, and fails on a difference. The command run before the commit:

```sh
./.scripts/mnemo-fixture-check.sh
./.scripts/fixture-drift-check.sh
```

## 1.3 The baseline of the hypothesis

Not measured: this is a person's read-only step on the memory graph of the `graphos-studio` space,
and this session does not read that graph. The figures (the wait of each `direction` step and the
delay before its resume), the number of waits and the query go here before the hypothesis is read.

## 6. The question and gate controls

The thread draws its answer form with `Mnemo.Decode.fieldsForSchema`, the pure function that turns an
answer schema into fields with their required mark, and builds the write with
`api/answerBody`/`approveBody`. `mnemo-decisions` is not implemented in this repository (only its
proposal and tasks exist), so there is no answer form to reuse here; the page provides its own, of the
same shape, as decision 6 provides for that case. Task 6.3 (the *forms are reused when present*
scenario) is therefore not observable until `mnemo-decisions` lands, and stays open.

## 8. The live checks

Blocked on 2026-11-30: `console-start-run` is not merged into `poc-graphos` origin/main and the Mnemo
pin of the dev stack is still `d5d7b6e3`, whose console serves no `/api/workflows` and no
`POST /api/runs`. The page hides the picker on a `404` and says the console does not list startable
workflows yet. Tasks 8.1 to 8.4 stay open until the pin moves.
