## 1. Viewer boot

- [x] 1.1 Move the payload expansion and indexes into `indexPayload(payload)`; nothing keeps the payload's node/edge arrays afterwards
- [x] 1.2 `startViewer(payload)`: index, then `loadState()` (hash → session → Overview), then wire the page and render; hide the loading text
- [x] 1.3 `bootViewer()`: inline payload → start at once; otherwise fetch the URL from `graphos-payload-api` (default `api/payload`) once, same-origin credentials, `response.json()` once, check the shape, start
- [x] 1.4 Messages in `#loading` (error style in viewer.css): `file://` (no request), unreachable server, HTTP error (server `error` + `hint`, else status), malformed payload; `bootPromise` settles true/false

## 2. Tests

- [x] 2.1 Harness: head metas for `document.querySelector('meta[name=...]')`, configurable fetch, `booted()`
- [x] 2.2 `tests/viewer/remote-boot.test.mjs`: remote boot (one request, one parse), deep link after the fetch, meta URL and default, `file://` message without request, unreachable, 413 with hint, 404 without JSON, malformed answers, embedded mode without request, no global keeps the payload
- [x] 2.3 `browser-smoke.mjs` waits on `bootPromise` and logs boot time and heap; run against a remote-mode `graph.html` served by a Graphos build with `GET /api/payload` (300,000 nodes, 637,869 edges) and against an embedded `file://` document
