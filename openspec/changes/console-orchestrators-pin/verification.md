# Verification: console-orchestrators-pin

## 1.1 Preconditions

`console-orchestrators` is merged in `poc-graphos` as #62 (`a4b7316`), #64 (`602265d`) and #81
(`a6f65c1`). The pin of `dev-stack/pins.json`, `33029fddbcac3ac9abf5fa8deba41401ff85734f`, already
holds all three (`git merge-base --is-ancestor <each> 33029fd` succeeds), and `origin/main`
(`52b19b9`) has no change to `UseCase/Orchestrators.hs` or to the fixtures after it.

## 2.1 Pin

No move is needed: the pin already holds the routes. The Heartbeats view failed because the Studio
decoded the old hand-written shape, not because the console lacked the route (issue #57).

## 2.2 Fixtures

Under `tests/Mnemo/fixtures/console-orchestrators/`: `orchestrators.json`, `start.json`, `stop.json`
and `beat-refused.json` are byte copies of the poc-graphos files at the pin; `orchestrators-real.json`
is `GET /api/orchestrators` of a console running on the dev stack (a space with no entry); the
three-cases and one-bad-item files are built from them. `provisional/orchestrators-list/` and
`provisional/writes/` are deleted.

## 2.3 Differences between the provisional contract and the emitted one

| Provisional | Emitted | Decoder change |
|---|---|---|
| `name`, `directory` always strings | `null` for a space with no entry (`supervised` false) | `Maybe`; the label is the space |
| flat `pid`, `host` | `holder { pid, host, since, controls } \| null` | `Holder` record |
| flat `last_heartbeat`, `sequence`, `held`, `launched`, `left_to_person`, `causes` | `heartbeat { at, sequence, held, launched, left_to_person, causes } \| null` | `Heartbeat` record |
| `controls { start, stop, beat }` | `holder.controls`, a list of `stop` and `beat` | Start is offered for a supervised, not-live entry; Stop and Beat by the list |
| `workflows` per card | absent | dropped from the card |
| `holding` per card | top-level `processes`, `pid`, `host`, `since`, `what` nullable | `Orchestrators.processes`; `HeldRun` fields `Maybe` |
| `last_exit` a string | `{ code, at } \| null` | `LastExit` record |
| absent | `supervised`, `state`, `last_start`, `next_start`, `stopped_by`, `program`, `wrapper`, `config`, `interval_seconds` | new fields |
| `recorded` text and `orchestrator` wrapper in a write answer | the item itself with its `digest`; a refusal is `{ error }` (409 adds `item`) | `Recorded` text is built from the item; `error` is read as the decision |
| one failing item fails the whole list | per-item decode | `decodeCards`, `skipped`, `firstError` |

An item with no `name` has no route to write to, so the view offers it no control (a live
unsupervised space shows its holder, never a button).

## 3.1 Live check

Not done by an agent. It needs a person at the keyboard with `devenv up` on several spaces: start a
dead orchestrator, stop a live one, beat now, open a held run from its row, and compare with
`mnemo orchestrate status`. The task stays unticked. A console running on the dev stack answered
`GET /api/orchestrators` with the shape of `orchestrators-real.json`.

## 4 Checks

`elm-test` 859 passed, `elm-review` clean, `elm make src/Mnemo/Main.elm` builds,
`.scripts/fixture-drift-check.sh` and the other CI scripts pass.
