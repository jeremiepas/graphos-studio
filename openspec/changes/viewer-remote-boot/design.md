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

### D2 — Index once, keep nothing of the payload

The top-level expansion becomes `indexPayload(payload)`, called by `startViewer`. `response.json()` parses the body once. The expanded node objects share the payload's id strings, and once `startViewer` returns no variable references the payload's arrays. On the 300,000-node / 637,869-edge synthetic graph (59.5 MB payload), the JS heap after GC is 102 MiB once booted.

### D3 — State restore after indexing

`loadState()` (hash → sessionStorage → Overview, with the stale-reference check) needs the indexes. It now runs in `startViewer`, after `indexPayload`, so a deep link restores in remote mode exactly as in embedded mode. Until then `viewerState` is the initial state and nothing renders.

### D4 — Messages, not exceptions

`file://` is detected before any request. The `#loading` element, already the slot of Graphos' static "requires graphos serve" notice, shows the outcome:
- `file://`: how to open the graph instead.
- Server unreachable: check that `graphos serve` runs with its API.
- HTTP error: the server's `error` and `hint` when it sent JSON, else the status.
- Malformed answer: "not a graph payload".

`bootPromise` settles to `true` or `false`. Tests and the smoke check wait on it.

## Risks / Trade-offs

- [Payload near the 256 MiB cap → long parse, high memory] → The server cap bounds it, and the 413 message points to graphos-studio.
- [Older `graphos serve` without `/api/payload`] → 404, shown as "HTTP 404"; upgrading Graphos fixes it.
- [`--no-api` serve] → the request fails with 404, and the message names `--no-api`.

## Migration Plan

Additive. Embedded documents boot as before (synchronously at DOMContentLoaded).
