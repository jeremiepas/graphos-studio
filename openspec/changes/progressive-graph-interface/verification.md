# Verification — progressive-graph-interface (client half)

Run on 2026-12-13 on the reference machine.

## Server under test

`graphos serve` built with `cabal build exe:graphos` from a `git archive` of Graphos `origin/main`
(`791a3ef2`, which contains the slice and group API of #328, `6f19a714`), started as

```bash
graphos serve --graph corpus/graph.json --dir corpus \
  --frontend-dir <this checkout>/public --port 8099 --host 127.0.0.1
```

with no `GRAPHOS_API_KEY` set (so the server's local dev token `graphos-dev` authorises the one
group-set save and the one mutation of the walk), and `public/studio.js` built with
`elm make src/Main.elm --optimize --output=public/studio.js` from this branch.

## Corpus

`verification/gen.py` (seed 7): 16,000 nodes, 37,760 edges, 44 communities — one of 6,000
members, three of 2,000, forty of 100. Every node with index divisible by 50 is labelled
`auth token handler …` (320 nodes, in every community), every 70th `spec test …`. Each
community's first node is a hub. `graph.json` carries no `community_aggregates`, so the server
derives them (`aggregates_source: derived`).

## Browser

Headless Chromium 155 (`nixpkgs` `chromium-155.0.8059.39`) driven by `playwright-core` 1.62.1.
The walk wraps `vis.Network` from the harness (after the page loads, before Connect) to read the
live network; the application code is not changed for the test.

```bash
PLAYWRIGHT_CORE=<playwright-core> CHROMIUM=<chromium> STUDIO_ORIGIN=http://127.0.0.1:8099 \
  node verification/walk.js        # needs a freshly started server: it mutates the graph
PLAYWRIGHT_CORE=<playwright-core> CHROMIUM=<chromium> node verification/embedded.js
```

## Results

`walk.js`: **33/33 checks passed**. `embedded.js`: **passed**.

```text
PASS  boot: overview rendered from /api/slice/overview  — {"bootMs":147}
PASS  boot: no community, neighbourhood or graph.json request  — ["/api/slice/overview","/api/query?q=__studio_probe__&budget=1","/api/groups"]
PASS  boot: one overview request (the probe is the boot payload)
PASS  boot: one dot per community on the canvas  — 44
PASS  drill-down: first page of community 0 only, size 500  — ["/api/slice/community?id=0&size=500"]
PASS  drill-down: the hub of the community is on the first page  — {"id":"n0_0","value":800}
PASS  drill-down: next page follows the cursor  — "/api/slice/community?id=0&size=500&cursor=37585f06%3A500"
PASS  drill-down: 1,000 members drawn after two pages  — 1000
PASS  groups: evaluate and resolve requested  — ["/api/groups","/api/groups/resolve","/api/groups/resolve","/api/groups/evaluate?q=auth%20token&size=1"]
PASS  groups: whole-graph count (320) though only part is resident  — "320 matches · 320 coloured · 23 resident"
PASS  groups: a resident member takes the group colour  — "#e8833a"
PASS  groups: the set is saved to the server store (PUT /api/groups)
PASS  groups: an unloaded community holding members has the group ring on the overview  — "#e8833a"
PASS  selection: the node neighbourhood is fetched  — ["/api/slice/neighborhood?id=mod_Auth&depth=1&limit=200"]
PASS  tuning: link distance moves the running layout  — {"before":{"x":48,"y":748},"after":{"x":-127,"y":1123}}
PASS  tuning: selection survives  — ["mod_Auth"]
PASS  tuning: no node removed or re-added (no re-mount)  — {"before":{"add":10,"remove":12,"update":0},"after":{"add":10,"remove":12,"update":1}}
PASS  tuning: degree scaling off restyles in place  — 1
PASS  tuning: physics off freezes the simulation  — false
PASS  budget: page size 2,000 applies to the next requests  — ["/api/slice/community?id=2&size=2000","/api/slice/community?id=3&size=2000"]
PASS  budget: resident nodes within the 4,000 budget (+ protected)  — 4000
PASS  budget: returning to an evicted community refetches it  — {"c1Before":1,"c1After":2}
PASS  reload: the group comes back
PASS  reload: the tuned link distance comes back
PASS  reset: link distance back to 100
PASS  replacement: the server graph is mutated  — 200
PASS  replacement: the stale cursor is refused (409) and the user is told  — 1
PASS  replacement: the overview is reloaded  — {"ovBefore":2,"ovAfter":3}
PASS  replacement: the current community is fetched again under the new hash
PASS  deep link: overview, community 1, then the node neighbourhood, nothing else  — ["/api/slice/overview","/api/slice/community?id=1&size=500","/api/slice/neighborhood?id=mod_Auth&depth=1&limit=200"]
PASS  deep link: the addressed node is selected  — ["mod_Auth"]
PASS  portability: a fresh browser context adopts the server group set with its colour
PASS  session: no request for graph.json  — 45
largest response {"path":"/api/slice/community?id=1&size=2000","status":200,"bytes":633949}
requests {"/api/slice/overview":4,"/api/query":3,"/api/groups":5,"/api/slice/community":11,"/api/groups/resolve":15,"/api/groups/evaluate":4,"/api/slice/neighborhood":2,"/api/cypher/mutate":1}

33/33 checks passed
{"requests":[],"drawn":3,"expected":3,"slicePanel":false,"tuningPanel":true}
PASS embedded: no request, every member drawn, no slice panel
```

Request totals over the two remote sessions of the walk (the second is the deep-link tab):
`/api/slice/overview` 4 (two boots, the reload, the reload after the graph replacement),
`/api/slice/community` 11, `/api/slice/neighborhood` 2, `/api/groups` 5 (GET at each boot, one
PUT), `/api/groups/evaluate` 4, `/api/groups/resolve` 15, `/api/query` 3 (the connect probe),
`/api/cypher/mutate` 1 (the walk's own mutation). No request for `graph.json`. The largest
answer was a 2,000-member page, 634 KB.

## Scenario walk

| Spec scenario | How it was checked |
|---|---|
| Embedded mode is unchanged | `embedded.js` (no request, every member drawn, no slice panel); `PayloadTest` "embedded"; every pre-existing test unchanged and green |
| Boot on a large graph | walk "boot" (one overview request, no node or edge request, 44 dots) and "session: no request for graph.json"; `PayloadTest` "no full-graph request". The 4.4 GB corpus itself was not run: no request depends on the graph size, the server caps every answer |
| Drill-down pages hubs-first | walk "drill-down" (page of 500, hub first, cursor, 1,000 drawn); `PayloadTest` "two of five pages say 800 of 2000" |
| Fresh tab on a node | walk "deep link" (exactly overview → community 1 → neighbourhood of `mod_Auth`, node selected); `PayloadTest` "deep-link restore" |
| Eviction under budget pressure | walk "budget" (4,000 resident under a 4,000 budget, refetch on return); `BudgetTest` with the 4 × 2,000 under 5,000 scenario |
| Protected nodes survive | `BudgetTest` "protected residents" (unit only: the Studio has no path highlight; selection and pins use the same protection set) |
| The graph is replaced mid-session | walk "replacement" (409 on the old cursor, notice, overview reloaded, community refetched); `BudgetTest` "graph replacement" |
| Counts cover unloaded regions | walk "groups" (320 matches with 23 resident; ring on an unloaded community); `GroupsServerTest` |
| Reorder re-colours | `GroupsServerTest` "first match wins" (unit only) |
| Isolate and facet | `GroupsServerTest` "isolate ∧ code facet" (unit only) |
| Reload keeps the panel | walk "reload: the group comes back"; `GroupsServerTest` round-trips |
| (portability) another browser | walk "portability": a fresh browser context adopts the set saved with `PUT /api/groups`; file import/export round-trip in `GroupsServerTest` |
| Link distance on a drill-down | walk "tuning" (a node moves; selection kept; no node removed or re-added; degree scaling restyles in place; physics off freezes) |
| Page size applies to the next fetch | walk "budget: page size 2,000 applies to the next requests"; `TuningTest` |
| Reset | walk "reset"; `TuningTest` |

## Not verified

- **The `html-lod-viewer` latency targets.** The walk records time to the overview (147 ms from
  Connect, 44 dots) but no frame timings; the targets were not measured against.
- **Dragging a node after physics is turned off.** The walk checks that the simulation is
  disabled (`physicsEnabled === false`), not a drag.
- **A graph change that keeps the hash.** `graph_hash` (`computeGraphHash` in Graphos
  `Domain/Graph/Core.hs`) covers node ids and edge pairs only. A property-only mutation (a
  relabel, a kind change) keeps the hash, so a client cannot tell that its resident slices are
  stale, and cursors stay valid. Observed: `SET n.label` left the hash at `37585f06`; a
  `CREATE` changed it. This is a server-side gap, reported to Graphos; the walk uses a structural
  mutation.

## Re-run after the review fixes

Re-run on 2026-12-13 with the review fixes of #29–#32 merged into this branch (order-safe slice
answers, eviction and retries; per-graph group sets and tuning; pending group requests; the
debounced tuning panel; the protected render cap; no freeze of a stabilising layout). Same
server, corpus and browser, fresh server start: `walk.js` **33/33**, `embedded.js` **passed**.
Request totals unchanged (`/api/groups/resolve` 15, `/api/slice/community` 11).

The first re-run caught one regression, fixed before this record: with the stabilisation guard,
turning live physics off did not freeze while the renderer still counted a stabilisation as
running. Turning live physics off now freezes at once (`Tuning.effects.freeze`), and the
`stabilized` event also ends the guard.
