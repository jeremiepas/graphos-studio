## Why

The studio copies the console's answers into `tests/Mnemo/fixtures/` and checked them by name in two
shell lists. `poc-graphos` #129 now publishes the contract: `mnemo/test/fixtures/console-api/manifest.json`
holds the `api_version` and the sha256 of every published file. The drift check should read that, and
the pin should move to a revision that has it.

## What Changes

- Move the Mnemo pin in `dev-stack/pins.json` to poc-graphos `ffe6c9d` (#129).
- Record the manifest at the pin as `dev-stack/console-api-manifest.json` (a byte copy: poc-graphos is
  private and has no release tarball yet, so CI cannot fetch it).
- `.scripts/fixture-drift-check.sh` verifies each studio copy of a published file by sha256 against the
  manifest, naming the file and the `api_version`; and, when a poc-graphos checkout holds the pin, that the
  recorded manifest is the one at the pin. Studio-only fixtures (`provisional/`, hand-made answers) are
  not checked.
- `Mnemo.Decode.expectedApiVersion` is the version the studio expects; the check fails when it differs
  from the manifest. The Mnemo page compares `GET /api/session` `api_version` (optional) with it and shows a
  muted line on a mismatch.

Not in this change: fetching the manifest in CI (needs a token for the private repository or a release
tarball), `contract.yml`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `dev-stack`: a requirement on the fixture drift policy.

## Impact

- `dev-stack/**`, `.scripts/fixture-drift-check.sh`, `src/Mnemo/Decode.elm`, `src/Mnemo/App.elm`,
  `tests/Mnemo/**`, `README.md`.
