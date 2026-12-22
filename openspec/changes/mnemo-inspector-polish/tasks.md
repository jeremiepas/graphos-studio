## 1. Page

- [x] 1.1 Attempt chip status colour (`Tokens`). Verify: `NodeViewTest`.
- [x] 1.2 Human chat note and question (`Chat`, `GraphView`). Verify: `ChatTest`.
- [x] 1.3 Wide retry panel (`NodeView`, `Tokens`). Verify: `NodeViewTest`.

- [x] 1.4 Single call to the console's retry route, 503 wording, fixtures `control-retry*.json`. Verify: `RunControlTest`, `fixture-drift-check.sh`.

## 2. Checks

- [x] 2.1 `openspec validate mnemo-inspector-polish --strict`; `elm-test`, `elm-review`, `elm-format --validate`, both `elm make`.
