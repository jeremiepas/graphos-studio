# Tasks

Client half of Graphos `progressive-graph-interface` (its unchecked tasks 2.1–2.4, 4.2–4.3,
5.1–5.2, 6.1 client walk and 6.2 client scenarios). Each group writes its checks with its code;
`elm make`, `elm-test` and `elm-review` stay green. Numbers in brackets are the Graphos task.

## 1. Payload seam and slice fetch [2.1]

- [x] 1.1 `Studio.Data.Slice`: decoders for `/api/slice/overview`, `/api/slice/community` and `/api/slice/neighborhood` as `graphos serve` emits them (string aggregate ids, `totals`, `page.size`, `page.loaded_through`, `next_cursor`, truncation flags) and the error classification (404, 409, 400); replace the speculative `/api/overview` probe and decoders
- [x] 1.2 `Studio.Data.Payload`: one interface with two implementations, `Embedded` (today's in-memory graph, requests nothing) and `Remote` (slice store keyed by the graph hash); `Studio.Data.Residency` holds the slices and projects the resident graph
- [x] 1.3 Check: embedded mode requests nothing and renders every community; the existing suite stays green unchanged (`PayloadTest` "embedded", all earlier tests)

## 2. Remote boot and drill-down [2.2]

- [x] 2.1 Boot from the overview probe alone (one request); drill-down fetches the first page hubs-first; "N of M members loaded" with the next page on demand; selection fetches the node's neighbourhood
- [x] 2.2 Deep-link restore: a fresh tab on `#/n/<community>/<node>` fetches the community, then the node's neighbourhood, and degrades to the community on a 404
- [x] 2.3 Check: no request of a session is a full-graph request; a deep link loads only the addressed community (`PayloadTest` "no full-graph request", "deep-link restore"); the live walk is 7.1

## 3. Memory budget and eviction [2.3]

- [x] 3.1 Slice-granular LRU with a protection set (current community, selection, pinned nodes; path highlight when the Studio has one); evicted communities fall back to their aggregate dot and refetch on return — `Residency.enforceBudget`, default budget 20,000 nodes; the Studio has no path highlight yet, the protection set takes any node set (tested with a cross-community path)
- [x] 3.2 Check: four 2,000-node communities under a 5,000 budget stay within budget with the current community intact and protected nodes kept; returning to an evicted community refetches — `BudgetTest`

## 4. Load state and hash mismatch [2.4]

- [x] 4.1 Hash handling: an answer carrying another `graph_hash`, or a 409 on a cursor, drops the slices, keeps the position, reloads the overview and says so; an answer issued under an older hash is ignored
- [x] 4.2 In-flight indicators, resident versus aggregate-only overview dots, error toasts with retry
- [x] 4.3 Check: mid-session graph replacement scenario — `BudgetTest` "graph replacement" (`Payload.answerFate`: merge, replaced, ignored after the drop, position refetched)

## 5. Groups [4.2, 4.3]

- [x] 5.1 Panel CRUD (name, query, color, order, hide, isolate); server membership through `POST /api/groups/resolve` and counts through `GET /api/groups/evaluate` in remote mode; first-match-wins colouring over community colours; presence dots on the overview — one whole-set resolve for effective counts, one evaluate per group for totals and per-community presence, one resolve per group over resident ids (≤ 5,000 per request) for colouring, so reorder, hide and isolate re-colour without a request
- [x] 5.2 Persistence in localStorage by graph hash, kept across a hash change; JSON export/import; load and save the server's group set (`GET`/`PUT /api/groups`)
- [x] 5.3 Check: precedence reorder; isolate ∧ facet; counts shown for unloaded regions; reload and import round-trip — `GroupsServerTest`

## 6. Live tuning [5.1, 5.2]

- [x] 6.1 One tuning state: physics (gravity, link distance, repulsion, on/off) and visuals (degree scaling, label threshold, edge opacity, arrows) applied through `setOptions` and dataset updates, no re-mount — `Studio.Tuning`, the `tune` message of `public/ports.js`
- [x] 6.2 Budgets: page size (≤ server cap, shown when capped), resident budget (lowering evicts), LOD cap; defaults equal today's constants; reset; localStorage by graph hash, loaded before the first render
- [x] 6.3 Check: next fetch uses the new page size; lowering the budget evicts; reload keeps tuning; reset restores the defaults — `TuningTest`

## 7. Client walk [6.1, 6.2]

- [x] 7.1 Remote boot → drill-down paging → eviction → tuning against a served synthetic corpus, headless, with a network log; record the results in `verification.md` (or why a step could not run) — 33/33 checks against `graphos serve` from Graphos `origin/main`; the latency targets were not measured (see "Not verified")
- [x] 7.2 Walk the client scenarios of the three specs and tick them in the last pull request — the scenario table of `verification.md`
