## Context

The contract is Graphos `openspec/changes/progressive-graph-interface` on `origin/main`
(`6f19a714`): `graph-slice-api` (hard caps: community page default 500 / cap 2,000,
neighbourhood default 200 / cap 2,000, depth cap 3; cursors `<hash prefix>:<offset>[:<skip>]`;
404 unknown id, 400 bad parameter, 409 stale cursor) and the group routes (`/api/groups/evaluate`,
`POST /api/groups/resolve`, `GET`/`PUT /api/groups`, `GET /api/groups/export`; version-1 group
set; `PUT` token-gated). The Studio already had a three-way source resolution (file, slices,
legacy) and a groups panel with local evaluation, both written before the server existed.

## Goals / Non-Goals

**Goals:** open a graph of any size from `graphos serve` without fetching it whole; keep file
mode and the legacy full fetch exactly as they are; make partial data visible.

**Non-Goals:** the HTML viewer of `assets/viewer/` (the `graph.html` document's `viewer.js`,
which reads `_payloadData`) — its remote boot is a separate piece of work; server changes.

## Decisions

### 1. One resident graph, projected from the slices

The remote store (`Studio.Data.Residency`) holds slices (one entry per community, accumulating its
pages, and one per node neighbourhood). `toGraph` projects their union, with the overview
aggregates, into the `Graph` every view already renders. Drill-down, detail, groups and scope
therefore work on resident data with no second code path.

| Alternative | Why not |
|---|---|
| Teach every view to ask the payload for its data | Doubles every view; embedded mode would change |
| Keep slices only in the store and render from it | The edit, scope and group code read `model.graph` |

### 2. Requests are derived from the position

`Payload.requestsFor payload position` names the missing slices: nothing on the overview, the
first page on a community, then the node's neighbourhood once its community is resident. The
same function serves a click, Back/Forward and a deep link, so a deep link loads only the
addressed community. Embedded mode answers `[]` for every position.

### 3. Answers are keyed by the hash they were asked under

Every request carries a ticket (origin, store hash at issue time). An answer issued under another
hash is ignored. An answer whose `graph_hash` differs from the store's, or a `409`, drops the
store, keeps the position, reloads `/api/slice/overview` and shows a notice. While it reloads
the store hash is empty and no slice is requested; a failed reload offers **Reload overview**.

Each request also gets a token, and only the answer to the latest request for a slice is taken,
so a retry, a request from before an eviction or one from an earlier session on the same graph
cannot clear or overwrite the current one. A community page is merged only when it continues
the walk: offset 0 for a community with no entry, otherwise the offset its cursor named, further
than what is loaded. An overview answer is taken only while the Studio waits for it from that
origin, and a probe only while it connects, so a late answer after a disconnect or a file drop
changes nothing.

### 4. Eviction is per slice, protection per node

Budget pressure evicts whole slices, least recently viewed first, never the current community's
or the selection's neighbourhood. Nodes in the protection set (selection, pinned) survive an
evicted slice as retained nodes; they are released when no longer protected. An evicted
community has no entry, so it renders nothing until it is fetched again.

### 5. Groups: server membership, client precedence

In remote mode a group's members are what the server says: `POST /api/groups/resolve` gives the
raw and effective counts, per-community effective counts (the overview presence dots) and the
winning group of every resident node; `GET /api/groups/evaluate` gives a group's total. The
client keeps first-match-wins by panel order when it colours, so a reorder re-colours at once and
the resolve confirms the counts. File and legacy modes keep the local evaluation.

### 6. Tuning goes through `setOptions` and dataset updates

The tuning state is one record with a defaults table equal to the constants of `ports.js`. A
change sends a `tune` message: `network.setOptions` for physics and edges, `DataSet.update` for
node and edge styles — no `clear`, no re-mount, so the selection survives.

## Risks / Trade-offs

- An edit in remote mode changes the server hash, so the next slice answer drops the caches.
  Correct (the server is the source), at the cost of a refetch.
- The checks that need a browser are run headless against a locally built `graphos serve`; when
  they cannot run, `tasks.md` says so.
