## Why

When Graphos writes `graph.html` in remote mode (an estimated payload above the 32 MiB embed threshold, or `--html-mode remote`), the document carries no graph: the payload marker is `null`. The static viewer (`assets/viewer/viewer.js`) reads `_payloadData.strings` at load, throws, and shows nothing. Every graph above the threshold is therefore unviewable in `graph.html` (issue #42).

## What Changes

- The viewer boots in two modes. In embedded mode it uses the inline payload, as today. In remote mode it fetches the payload once from the endpoint the document names (`<meta name="graphos-payload-api">`, default `api/payload`, served by `graphos serve`), then boots the same way.
- Opened from `file://`, a remote-mode document shows a message saying how to open it (graphos serve, or graphos-studio). It sends no request and throws no error.
- A failed load (server unreachable, an HTTP error such as the server's 413 above its cap, an answer that is not a payload) shows the reason in place of the graph.
- The fetched payload is parsed once and kept as the pipeline payload, exactly like an inline one, so the view selector and Back return to the pipeline graph without refetching (design.md D2 records the trade-off).
- A view address (`v=`) is handled after the asynchronous boot: the view selector waits for it.
- Node tests cover remote boot with a fake fetch, the `file://` message and each failure. `browser-smoke.mjs` waits for the boot to settle in either mode.

## Capabilities

### New Capabilities

- `static-viewer-boot`: how the static HTML viewer obtains its graph data (inline or from graphos serve) and what it shows when it cannot.

### Modified Capabilities

- none

## Impact

- **Code**: `assets/viewer/viewer.js` (payload indexing moved into a function, boot section), `assets/viewer/viewer.css` (error style of the loading message).
- **Tests**: `tests/viewer/harness.mjs` gains head metas and a configurable fetch; `tests/viewer/remote-boot.test.mjs` is new.
- **Depends on**: Graphos serving `GET /api/payload` and naming it in remote-mode documents (Graphos change `viewer-remote-payload`). Against an older `graphos serve` the request answers 404 and the viewer shows that reason.
- **Out of scope**: slice-by-slice loading for graphs larger than a browser can parse in one piece. Those belong to the Studio's progressive viewer, and the server refuses them with 413.
