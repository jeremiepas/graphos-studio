## 1. Preconditions

- [ ] 1.1 Confirm `console-orchestrators` is merged in `poc-graphos` and note the rev. Verify: `verification.md` names it.

## 2. Pin and fixtures

- [ ] 2.1 Move the Mnemo pin in `dev-stack/pins.json` and `devenv.nix` to that rev. Verify: `devenv shell` builds the console.
- [ ] 2.2 Replace each orchestrator file under `tests/Mnemo/fixtures/provisional/` with the emitted one and delete it from `provisional/`. Verify: `devenv tasks run studio:test` passes.
- [ ] 2.3 List each shape difference and its decoder change in `verification.md`. Verify: none left unrecorded.

## 3. Live check

- [ ] 3.1 With `devenv up` on several spaces, by keyboard only, start a dead orchestrator, stop a live one, beat now, and open a held run from its row. Record each write and answer. Verify: `mnemo orchestrate status` shows the same orchestrators.

## 4. Docs and CI

- [ ] 4.1 Update `README.md` and the `provisional-fixtures.sh` output. Verify: no text says the route is awaited.
- [ ] 4.2 `openspec validate console-orchestrators-pin --strict`, `elm-review` and the Mnemo build pass.
