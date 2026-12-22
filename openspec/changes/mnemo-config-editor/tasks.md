## 1. Rules and fixtures

- [x] 1.1 `Mnemo.Config`: leaf and section decoders, plan and refusal decoders, editor kinds, drafts, bodies. Verify: `ConfigTest` decoding, editors, requests.
- [x] 1.2 Flows: preview, recheck and conflict, apply, `400`/`403`/`404`/`422`/`503`, read-only. Verify: `ConfigTest` flows.
- [x] 1.3 Fixtures under `tests/Mnemo/fixtures/console-config/`, embedded in `Fixtures.elm`, listed in the drift check. Verify: `.scripts/fixture-drift-check.sh`.

## 2. Page

- [x] 2.1 `Api.getConfig`, `Api.postConfig`, `Api.writes`; `State` wiring, guard for a dirty form. Verify: `AppTest` writes list, `ConfigTest` guard.
- [x] 2.2 `Mnemo.ConfigView`, the navigation entry, `Components.checkbox`, config rules in `Tokens`. Verify: `ConfigTest` page tests.

## 3. Docs and checks

- [x] 3.1 README paragraph; `openspec validate mnemo-config-editor --strict`; `elm-test`, `elm-review`, both `elm make`, the three scripts.
- [x] 3.2 (done in poc-graphos #122 `config-edit-in-place` and in graphos-studio `mnemo-config-editor-v2`) Follow-ups in poc-graphos: a content hash in `GET /api/config`, key removal in `fields`, dotted names, a read-only flag.
