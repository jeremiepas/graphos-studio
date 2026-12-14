## 1. Viewer boot

- [x] 1.1 Boot through `expandPayload` (json-graph-web-view): `startViewer(payload)` keeps it as `pipelinePayload` (returned by `embeddedPayload()`, used by Back from a view), expands it, then `loadState()` (hash → session → Overview, pending `v=`), wires the page and renders; hides the loading text
- [x] 1.2 `graphosViewer.ready()`; the view selector waits for it before reading the catalog or a pending view, and stays inert after a failed boot
- [x] 1.3 `bootViewer()`: inline payload → start at once; otherwise fetch the URL from `graphos-payload-api` (default `api/payload`, same origin only) once, `response.json()` once, check the shape, start; `.then(start).catch(message)`
- [x] 1.4 Messages in `#loading` (error style in viewer.css): `file://` (no request), other origin, unreachable or 404 (`--no-api`), HTTP error (server `error` + `hint`, else status), unparsable body, malformed payload, start/render failure; `bootPromise` settles true/false

## 2. Tests

- [x] 2.1 Harness: head metas for `document.querySelector('meta[name=...]')`, configurable fetch, `booted()`
- [x] 2.2 `tests/viewer/remote-boot.test.mjs`: remote boot (one request, one parse), deep link after the fetch, meta URL and default, other origin refused, `file://` message without request, unreachable, 413 with hint, 404 with the `--no-api` hint, other status without JSON, unparsable body, malformed answers, render failure (remote and embedded), embedded mode without request, the payload held once as the pipeline payload, view then Back to the pipeline without refetch, `v=` deep link after the async boot, selector gated on the boot (and inert after a failed one)
- [x] 2.3 `browser-smoke.mjs` waits on `bootPromise` and logs boot time and heap; run against a remote-mode `graph.html` served by a Graphos build with `GET /api/payload` (300,000 nodes, 637,869 edges) and against an embedded `file://` document
