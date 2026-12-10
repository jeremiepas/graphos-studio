## 1. Preconditions

- [x] 1.1 Confirm `console-delivery` is merged in `poc-graphos` (PR #68, `44d0d95`) and that `11a0709` holds
  the five emitted files. Verify: `verification.md` names both revs.

## 2. Pin and fixtures

- [x] 2.1 Move the Mnemo pin in `dev-stack/pins.json` to `11a0709cd8b527320f69c2214eda78433269a8eb`, version
  `0.1.0.24`, and the README line that names it. Verify: `scripts/dev-stack/fetch-mnemo.sh` builds the console.
- [x] 2.2 Copy the five emitted delivery files into `tests/Mnemo/fixtures/`, delete them from `provisional/`, point
  the tests at the new paths and list the files in `.scripts/mnemo-fixture-check.sh` as merged. Verify:
  `devenv tasks run studio:test` passes and the fixture check prints no provisional delivery file.
- [x] 2.3 List each shape or text difference and its decoder or test change in `verification.md`. Verify: none left
  unrecorded.

## 3. Live check

- [ ] 3.1 Needs a person and the real store: with the pinned console on the `solario` space and
  `--frontend-dir public/mnemo`, open Deliveries and compare the list with `mnemo delivery status` and one board
  with `mnemo delivery status <issue>`; look at the Heartbeats view too. Give no approval. Verify: the result is
  recorded in `verification.md`.

## 4. Docs and CI

- [x] 4.1 Update the README text that calls the delivery fixtures provisional. Verify: no text says the delivery
  routes are awaited.
- [x] 4.2 `openspec validate console-delivery-pin --strict`, `elm-review` and `devenv tasks run studio:ci` pass;
  record the outputs in `verification.md`.
