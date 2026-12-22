## 1. Rules and requests

- [x] 1.1 `RunControl`: `RetryStep` target, `retryRoute`, `retryRequest` (form body), `retryAvailability`. Verify: `RunControlTest`.
- [x] 1.2 `Api.retryWithNote` chains retry then resume; `Api.writes` lists the route. Verify: `AppTest` writes list.

## 2. Page

- [x] 2.1 `NodeActions.Retry` and the rail rule. Verify: `NodeActionsTest`.
- [x] 2.2 `NodeView` panel: reason, log tail, name, note (`UI.textArea`), refusals inline. Verify: `NodeViewTest`.
- [x] 2.3 `State`: send, answer through `GotRerun`, refresh. Verify: `NodeViewTest` (409, success).

## 3. Docs and checks

- [x] 3.1 README paragraph; `openspec validate mnemo-retry-note --strict`; `elm-test`, `elm-review`, both `elm make`.
- [x] 3.2 (done in mnemo-inspector-polish, poc-graphos #121) When poc-graphos #93 lands: switch to `/api/runs/<run>/retry`, drop the note limits from the help text.
