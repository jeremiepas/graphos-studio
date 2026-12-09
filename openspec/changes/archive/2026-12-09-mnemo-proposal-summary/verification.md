# Verification

Record of the contract the page is built against, the fixture it reads, the shape
differences the real fixture showed, and the live check. Measurements carry the date
and the command.

## Dev stack and the command

| Field | Value |
|---|---|
| Elm pin | `0.19.2` (`dev-stack/pins.json`, the nixpkgs revision `.github/workflows/studio.yml` pins) |
| Toolchain | `elm 0.19.2`, `elm-test 0.19.2-1`, `elm-format 0.8.8`, `elm-review 2.13.5` |
| CI task | `devenv tasks run studio:ci` (build · `elm-test` · `elm-review` · fixture drift · Mnemo entry · token lint) |
| Baseline | `studio:ci` green, 354 tests, on 2026-11-30, before the section's tests |
| After the change | `studio:ci` green, 369 tests, on 2026-12-01 |

No test reaches a console. The decoder and the section are tested against the fixture
below.

## The route and the fixture

`poc-graphos` `origin/main` at `7348255` (`mnemo: release 0.1.0.19`) serves
`GET /api/runs/<run>/proposal`, added by the change `run-proposal-summary` (merged in
`de19b9f`, `run-proposal-summary: slice 1 (#57)`). A run that works on no OpenSpec
change is answered `404`.

The fixture is `mnemo/test/fixtures/console-api/proposal.json` at that commit. It is
held here as `tests/Mnemo/fixtures/proposal.json`, copied byte for byte:

```
49f1e4134d9d4bd208bfa177d747b5ea6f23b37c48cd001a81e4548d4e5eef1a  proposal.json
```

The embedded constant `proposalJson` in `tests/Mnemo/Fixtures.elm` is the same answer,
the way every other console fixture is held for `elm-test`.

## Shape differences and the decoder change they needed

The contract's prose lists the fields. The first held test read them at the top level;
the real fixture nests three groups. The decoder was changed to read them where the
console puts them:

| Held test expected | The real fixture | Decoder change |
|---|---|---|
| `new` and `modified` at the top level | `capabilities.new`, `capabilities.modified` | `D.at [ "capabilities", "new" ]` and `D.at [ "capabilities", "modified" ]` |
| `done` and `open` at the top level | `tasks.done`, `tasks.open` | `D.at [ "tasks", "done" ]` and `D.at [ "tasks", "open" ]` |
| `source` or a top-level path | `paths.proposal` (with `paths.tasks` beside it) | `D.at [ "paths", "proposal" ]` |
| a `what_changes` entry is one line | an entry carries real newlines and a sub-bullet | the decoder keeps each string as given; the section wraps it and adds no cut |
| `why` and `summary` are strings | same, but the fixture's `why` names the gate the section serves | no change |

`summary`, `why` and `what_changes` are strict: a body that drops the summary or the
What Changes, or renames a field, fails the decoder. `change`, `digest`, `run` and
`source` are in the answer and are not part of the section, so the decoder ignores
them rather than copying a second model of the proposal.

## The decoder and the section's tests

- `tests/Mnemo/DecoderTest.elm` decodes the held answer in full, and fails on a body
  with the summary removed, a body with `what_changes` renamed, and a body with the
  summary renamed.
- `tests/Mnemo/AppTest.elm` covers the section: a full proposal (summary, Why, three
  What Changes, two new capabilities, one modified capability, two done and one open,
  and the source path); a proposal with no tasks and one capability; selecting another
  run reads its own proposal; a `404` shows no section and no error; an answer that
  does not decode and a `401` on a first read show the console's error and no partial
  section; a later failed read keeps the last proposal and offers a retry; the
  read-only request list; the refresh rule; the accept-proposal gate versus another
  gate; and the keyboard reachability and labels.

Command: `devenv tasks run studio:ci` (or `devenv shell -- elm-test`). 369 tests pass.

## The live check

The route is served at the `origin/main` above, and the fixture copied from it is byte
for byte the answer the decoder tests pass on; the view and update tests drive the
section from that answer and from the `404`, the `401` and the decode failure. The dev
stack's Mnemo pin is still `d5d7b6e3cb66e46b8cc52d854cdd00e083b36cbe`, which predates
the route, so a live console started from the current pin answers `404` and the page
shows no section, as the `404` scenario requires. The live check against a running
console follows the pin move; until then the fixture is the contract.
