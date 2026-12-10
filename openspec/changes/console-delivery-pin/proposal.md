## Why

The Deliveries view of the Mnemo page (`mnemo-deliveries-view`, archived change `mnemo-deliveries`, release
v0.1.9) was built against hand-written fixtures in `tests/Mnemo/fixtures/provisional/`, because the console did
not serve `/api/deliveries` yet. The companion change `console-delivery` of `poc-graphos` was merged on
2026-12-10 (PR #68, `44d0d95`), and `main` is now `11a0709` (mnemo 0.1.0.24). The dev stack still pins the console
at `d5d7b6e`, which has no delivery route, so the view says "not served" and the 40 delivery workflows of the
`solario` space are visible only with `mnemo delivery status` and in Obsidian. This is task 5.1 of the archived
change, made a change of its own as `console-orchestrators-pin` did for the orchestrators.

## What Changes

- Move the Mnemo pin in `dev-stack/pins.json` (and the README line that names it) from `d5d7b6e` to
  `11a0709cd8b527320f69c2214eda78433269a8eb`, version `0.1.0.24`.
- Replace the five delivery files under `tests/Mnemo/fixtures/provisional/` (`deliveries.json`, `delivery.json`,
  `delivery-approve.json`, `delivery-approve-given.json`, `delivery-approve-unknown.json`) with byte copies of
  the emitted `mnemo/test/fixtures/console-api/` files, delete them from `provisional/`, and list them in
  `.scripts/mnemo-fixture-check.sh` as merged copies.
- Change a decoder or a test only where a copy breaks it, and record each difference in `verification.md`.
- Update the README text that says the delivery fixtures are provisional.

Not in this change: console code (`poc-graphos`); new view behaviour; the orchestrator fixtures, which
`console-orchestrators-pin` replaces once that change's last slice is merged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `mnemo-deliveries-view`: its fixtures requirement now names the copies at the pinned rev, with no provisional
  delivery fixture left, and the pinned console serves the routes.

## Impact

- `dev-stack/pins.json`, `tests/Mnemo/fixtures/**`, `tests/Mnemo/DeliveriesTest.elm` and `src/Mnemo/Deliveries.elm`
  (only if a shape differs), `.scripts/mnemo-fixture-check.sh`, `README.md`, `verification.md`.
- **Side effect of the pin:** the rev also serves `/api/orchestrators` (slices 1 and 2 of `console-orchestrators`),
  so the Heartbeats view stops saying "not served" and reads the real route, still decoded against its
  provisional fixtures. The live check of task 3.1 looks at it; any mismatch is recorded, not fixed here.
