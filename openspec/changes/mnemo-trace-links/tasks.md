## 1. Fixtures and decoders

- [x] 1.1 Copy `step-run.json`, `step-run-grafana.json` and `trace-health.json` from poc-graphos
      `console-trace-links` (#128) byte for byte into `tests/Mnemo/fixtures/console-trace/`, embed them in
      `tests/Mnemo/Fixtures.elm`, check them in `.scripts/fixture-drift-check.sh` and list them in
      `.scripts/mnemo-fixture-check.sh`.
- [x] 1.2 Write failing tests for the step-run decoder (ids with and without a template, an older console) and
      the health decoder, then `StepRunDetail` fields and `Mnemo.TraceHealth`. Verify: they pass.

## 2. Address checks

- [x] 2.1 Write failing tests for `validateTemplate` and `grafanaLink`, then `Mnemo.TraceLink`.

## 3. Node view

- [x] 3.1 Write failing view tests (id and copy, Open in Grafana, no template, refused address, older console),
      then the Trace section of `Mnemo.NodeView`.

## 4. Trace health panel and editor

- [x] 4.1 Write failing tests for the panel (unseen results, failure, 404) and the template rule of the editor,
      then `Mnemo.TraceHealthView`, the state and the fetch, and the rule in `Mnemo.Config`.

## 5. Docs and gates

- [x] 5.1 README: the Trace section and the Trace health panel.
- [x] 5.2 Verify: elm-test, elm-review, elm-format --validate, both `elm make` targets, the `.scripts` checks and
      `openspec validate mnemo-trace-links --strict`.
