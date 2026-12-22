## 1. Pin and contract

- [x] 1.1 Pin poc-graphos `8cf9cce` (console API v4): `dev-stack/pins.json`, the manifest copy, `Mnemo.Decode.expectedApiVersion` = 4, the byte copies, the README. Verify: `.scripts/fixture-drift-check.sh`.
- [x] 1.2 Copy `config-space*.json` byte for byte, embed them, list them in the drift check. Verify: `.scripts/fixture-drift-check.sh`.

## 2. Editor

- [x] 2.1 `Mnemo.Config`: `scope`, `file`, `SelectScope`, `space` in the bodies, read-only reasons, late answers ignored. Verify: `ConfigSpaceTest` decoding and requests.
- [x] 2.2 `Mnemo.Api.getConfig` with `?space=`, `Mnemo.State` guard. Verify: `ConfigSpaceTest` requests.
- [x] 2.3 `Mnemo.ConfigView`: switch and file header. Verify: `ConfigSpaceTest` page.

## 3. Docs and checks

- [x] 3.1 README paragraph; `openspec validate mnemo-space-config --strict`; `elm-test`, `elm-review`, `elm-format --validate`, both `elm make`, the scripts.
