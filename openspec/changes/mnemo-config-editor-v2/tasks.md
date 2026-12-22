## 1. Contract and fixtures

- [x] 1.1 Copy the six `config*.json` of poc-graphos `console-api/` byte for byte into `tests/Mnemo/fixtures/console-config/`, embed them, list them in `.scripts/fixture-drift-check.sh`. Verify: `.scripts/fixture-drift-check.sh`.
- [x] 1.2 `Mnemo.Config`: path arrays (string path tolerated), `type`/`enum`, `hash`, `read_only`, `changed_paths`. Verify: `ConfigTest` decoding and editors.

## 2. Edits

- [x] 2.1 Bodies with `fields` as path-array entries, `remove: true` for a reset, the `hash`; no re-read before apply; `409` as conflict, `422` with `in_place: false` as not in place. Verify: `ConfigTest` requests and flows.
- [x] 2.2 Add and remove records: forms, staged additions and removals, ordering. Verify: `ConfigTest` editors, requests and page.

## 3. Page and docs

- [x] 3.1 `Mnemo.ConfigView`: dotted names editable, Add form, Remove, not-in-place notice, changed paths, comments note. Verify: `ConfigTest` page tests.
- [x] 3.2 README paragraph; `openspec validate mnemo-config-editor-v2 --strict`; `elm-test`, `elm-review`, `elm-format --validate`, both `elm make`, the scripts.
