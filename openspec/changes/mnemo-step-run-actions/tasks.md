## 1. Decoders and fixtures

- [x] 1.1 Copy `control-rerun.json` (merged) and `step-run.json` of `console-step-run-links` (as `step-run-links.json`, provisional) from `poc-graphos` `mnemo/test/fixtures/console-api/`, embed them in `tests/Mnemo/Fixtures.elm`, and verify `.scripts/fixture-drift-check.sh` and `.scripts/mnemo-fixture-check.sh` (with `POC_GRAPHOS_DIR`) pass
- [x] 1.2 Write the decoder checks first (page, trace, pretty-printed object output, string output unchanged, an older answer), then decode `stoppedBy`, `held`, `outputText`, `page` and `trace`; verify `elm-test`

## 2. The step run panel (#21)

- [x] 2.1 Write the view checks first (Trace link with `target="_blank"` and `rel="noopener noreferrer"`, "not available" without `page`, output block, "no output"), then add them to `viewStepRun`; verify `elm-test`

## 3. The reruns (#25, #26)

- [x] 3.1 Write the rule and request checks first (availability per step and run status, held run, missing name; body with `step` or `last_failed` and `note`; 200 and refusal decoding), then add `Mnemo.RunControl` and `Api.rerun`; verify `elm-test`
- [x] 3.2 Write the update checks first (one press sends once, no name sends nothing, a refusal keeps the selection and re-enables the control, a success shows the launch), then wire `RerunStep`, `RequeueRun`, `GotRerun` and the views; verify `elm-test`
- [x] 3.3 Add `POST /api/runs/<run>/rerun` to `Api.writes` and verify the writes test

## 4. The queued filter (#27)

- [x] 4.1 Write the checks first (`Status.ofRun`, the count, the filter, `queued (n)` in the row), then add the option and the tone; verify `elm-test`

## 5. Documentation and verification

- [x] 5.1 Document the panel, the reruns and the filter in the README's Mnemo page section
- [x] 5.2 Run the commands of `studio:ci` (both Elm entries, `elm-test`, `elm-review`, the fixture, entry and tweak checks, the colour lint) and `openspec validate mnemo-step-run-actions --strict`, all green

## After poc-graphos #69 merged

- [x] Promote `step-run-links.json` to merged in `.scripts/mnemo-fixture-check.sh`; it matches `step-run.json` of poc-graphos `7b100d4` byte for byte
