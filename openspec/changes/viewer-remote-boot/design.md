## Context

Graphos writes `graph.html` with the interned payload inline (`const _payloadData = {...}`) or, in remote mode, with `null` in its place plus head metas. Graphos change `viewer-remote-payload` adds `<meta name="graphos-payload-api" content="api/payload">` and makes `graphos serve` answer that path with the same interned JSON, built from the loaded graph, through the read origin policy, and refused with 413 above 256 MiB estimated. Before this change the viewer expanded the payload at top level, at script evaluation.

## Goals / Non-Goals

**Goals:** one code path after the data arrives (embedded and remote boot identically, including deep-link restore); a readable outcome for every failure; no second copy of a large payload kept alive.

**Non-Goals:** progressive (slice-based) loading; retry or polling; offline caching.

## Decisions

### D1 — Fetch the whole payload from the endpoint the page names

The remote document names its payload endpoint, and the viewer fetches it relative to the document: same origin under `graphos serve`, so no CORS. Without the meta, the viewer falls back to `api/payload`, which covers remote documents written before the meta existed.

*Alternatives:*
- **Boot from `/api/slice/overview` and page communities.** That makes the static viewer a second progressive client. Search, Full depth, Custom BFS and path search all assume the whole graph in memory and would need slice-backed rewrites. The Studio already is that client.
- **Fetch `graph.json` and convert it client-side.** It is about four times the payload (4.3 MB vs 1.1 MB on the Graphos repository graph), carries no aggregates, and the conversion would duplicate the server's interning.

### D2 — Parse once, keep one copy: the pipeline payload

The view selector (json-graph-web-view, #43) expands payloads through `expandPayload`/`loadPayload`, and returns to the pipeline graph from a view (its "Pipeline graph" entry, Back across a `v=` entry) by re-expanding the pipeline payload, which `embeddedPayload()` hands back. `startViewer` therefore keeps the fetched payload as `pipelinePayload`, exactly as embedded mode keeps `_payloadData`.

**Trade-off.** The first version of this change dropped the fetched payload after indexing, to save memory. Keeping it costs one parsed payload beside its expansion. The alternative was refetching (and reparsing) the whole payload each time a view is left, which is slower than holding it, and it is what embedded mode already pays.
- `response.json()` still parses the body once.
- Nothing else holds the payload. A test checks that `pipelinePayload` is its only holder.
- Measured on the 300,000-node / 637,869-edge synthetic graph (59.5 MB payload), JS heap after GC once booted: 102 MiB when the payload was dropped, 145 MiB with it kept. A return from a view costs no request.

### D3 — State restore after expansion, views after the boot

`loadState()` (hash → sessionStorage → Overview, with the stale-reference check) needs the expanded tables. It runs in `startViewer`, after `expandPayload`, so a deep link restores in remote mode exactly as in embedded mode. That is also where a `v=` address is recorded as the pending view.

The view selector reads that pending view and may replace the pipeline graph, so it waits for `graphosViewer.ready()`, a promise of the boot. Before the boot it requests nothing, so the catalog cannot arrive before the pending view is known, and the boot cannot overwrite a view loaded too early. After a failed boot it stays inert.

### D4 — Messages, not exceptions

`file://` is detected before any request. The `#loading` element, already the slot of Graphos' static "requires graphos serve" notice, shows the outcome:
- `file://`: how to open the graph instead.
- Payload URL on another origin: refused, because the payload only comes from the server that served the page.
- Server unreachable, or 404: check that `graphos serve` runs with its API (`--no-api`).
- Other HTTP errors: the server's `error` and `hint` when it sent JSON, else the status.
- Body that does not parse: says so in words, not as a `SyntaxError`.
- Malformed answer: "not a graph payload".
- A throw while starting (expanding or rendering, embedded or remote): "could not be displayed".

The boot chain is `.then(start).catch(message)`, so a throw in `startViewer` is reported instead of becoming an unhandled rejection. `bootPromise` settles to `true` or `false`. Tests, the smoke check and the view selector wait on it.

## Risks / Trade-offs

- [Payload near the 256 MiB cap → long parse, high memory] → The server cap bounds it, and the 413 message points to graphos-studio.
- [Older `graphos serve` without `/api/payload`] → 404, shown as "HTTP 404"; upgrading Graphos fixes it.
- [`--no-api` serve] → the request fails with 404, and the message names `--no-api`.

## Migration Plan

Additive. Embedded documents boot as before (synchronously at DOMContentLoaded).
