## Why

The server half of `progressive-graph-interface` is merged in Graphos (#328, `6f19a714`):
`graphos serve` answers `/api/slice/overview`, `/api/slice/community`,
`/api/slice/neighborhood` and the `/api/groups*` routes, every response bounded and carrying the
graph hash. Its `tasks.md` lists 19 client tasks as "moved to graphos-studio (#282), not built
there yet". Until they exist:

- **The Studio cannot open a large graph.** It probes `/api/overview`, a route the server never
  shipped, so a connection to a slice-serving server falls back to the full `/graph.json` fetch,
  which the Studio itself refuses above 100 MB. The Graphos export keeps `--html-mode embedded` as
  its default for the same reason.
- **The decoders describe a wire format that does not exist.** `Studio.Data.Source` decodes
  `community_id`, `total_members` and `total_size`; the server sends `community`,
  `totals.members`, `page.loaded_through`, `next_cursor` and per-direction truncation flags.
- **Groups count only what is resident.** The groups panel evaluates a substring subset locally
  and approximates the server count with `/api/query`, whose answer is a traversal, not the
  group's members.
- **Rendering parameters are constants** in `public/ports.js`.

## What Changes

- **A payload-source seam** (`Studio.Data.Payload`): embedded (the whole graph in memory, as
  today) or remote (slice-backed, keyed by the graph hash). Embedded mode requests nothing and
  renders exactly as before.
- **Remote boot and drill-down**: connect boots from `/api/slice/overview` alone; drilling into a
  community fetches its pages hubs-first and shows "N of M members loaded" with the next page on
  demand; selecting a node fetches its neighbourhood; a deep link fetches only the addressed
  community and node.
- **A slice-granular memory budget** with LRU eviction and a protection set (current community,
  selection, pinned nodes); an evicted community falls back to its aggregate dot and refetches.
- **Load state**: in-flight indicators, resident versus aggregate-only overview dots, error toasts
  with retry; a new graph hash or a `409` drops the caches, reloads the aggregates and says so.
- **Groups on the server**: membership and counts from `/api/groups/resolve` and
  `/api/groups/evaluate` over the whole graph, first-match-wins, presence dots on the overview,
  persistence in localStorage by graph hash, JSON export/import, and the server-side store
  (`GET`/`PUT /api/groups`).
- **A live tuning panel**: physics and visual parameters applied to the running network, page
  size, resident budget and LOD cap, reset to the documented defaults, persisted by graph hash.

## Capabilities

### New Capabilities

- `studio-progressive-viewer`: remote boot, paged drill-down, deep-link restore, memory budget,
  load state and hash handling over the Graphos `graph-slice-api`.
- `studio-query-groups`: the groups panel over the Graphos group endpoints.
- `studio-live-tuning`: the live tuning panel.

### Modified Capabilities

None in this repository (the Graphos specs `progressive-graph-viewer`, `query-groups` and
`live-render-tuning` are the source; these capabilities are their client side).

## Impact

- **Code**: `src/Studio/Data/{Slice,Payload,Residency}.elm` (new), `src/Studio/Api.elm`,
  `src/Studio/Groups.elm`, `src/Studio/Tuning.elm` (new), `src/Main.elm`, `public/ports.js`.
- **APIs**: consumed unchanged from Graphos `origin/main`; no new dependency.
- **Delivery**: a series of pull requests — (1) payload seam, remote boot, drill-down and hash
  handling; (2) memory budget, load state and error handling; (3) groups; (4) tuning.
