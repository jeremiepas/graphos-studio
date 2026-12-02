## Why

The Heartbeats view says "This console does not serve the orchestrators" because the dev stack pins the
Mnemo console at `jeremiepas/poc-graphos` rev `d5d7b6e`, which has no `GET /api/orchestrators`. The
companion change `console-orchestrators` (`poc-graphos`) adds the routes. Once it is merged, the Studio
must follow, or the message stays. This is task group 9 of the archived `mnemo-heartbeats-view`, made a
change of its own so it can start the moment the console is ready.

## What Changes

- Move the Mnemo pin in `dev-stack/pins.json` (and `devenv.nix`) to the rev that serves the routes.
- Replace every file under `tests/Mnemo/fixtures/provisional/` that belongs to the orchestrators by the
  emitted `mnemo/test/fixtures/console-orchestrators/` file; adjust decoders for each difference.
- Check live, with `devenv up` on several spaces, by keyboard only: Start, Stop, Beat now, a held run row.
- Update `.scripts/provisional-fixtures.sh` output and the README lines that say the route is awaited.

Not in this change: any console code (`poc-graphos`); new view behaviour.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `mnemo-heartbeats-view`: its fixtures requirement now names the emitted fixtures, not provisional ones.

## Impact

- `dev-stack/pins.json`, `devenv.nix`, `tests/Mnemo/**`, `src/Mnemo/Decode.elm` (only if a shape differs),
  `README.md`, `verification.md`.
- **Blocked** until `console-orchestrators` is merged in `poc-graphos`; do not start before.
