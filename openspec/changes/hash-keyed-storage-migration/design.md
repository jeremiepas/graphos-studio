## Context

See proposal.md for the problem. Stored state lives in localStorage under
`graphos-studio:{groups,tuning,editlog}:<identity>`; `public/ports.js` hands the whole snapshot
to Elm as `flags.stored` at start-up, and `persist` writes through a port. The identity is
`graph_hash` from `/api/slice/overview` (slices mode) or `Graph.fingerprint` of the body
(legacy connection, file mode). A mid-session replacement (`graphChanged`) already carries the
panel's groups to the new hash (`carryGroups`) and persists them; the carried tuning stays in
memory only. `Api.mutate` answers `Ok ()` with no hash, so the new identity of an edited graph
is only known at the next overview or full fetch.

## Goals / Non-Goals

**Goals:**

- No stored groups or tuning are lost because the hash moved under them, whether the Studio's
  own edit or the Graphos upgrade moved it.
- Reuse across versions is explicit unless the Studio itself caused the change.

**Non-Goals:**

- Keying storage by a stable identity (origin + path) instead of the hash: the hash keeps the
  corpus A/B isolation the `studio-data-sources` spec requires, and the server does not expose
  its output path.
- Carrying the edit log: its entries are pending edits made against one version.
- Garbage collection of old keys.

## Decisions

### A lineage record per source

`graphos-studio:lineage:<source>` holds `{ "hash": <identity>, "own_edit": <bool> }`, where
`<source>` is `origin:<url>` or `file:<name>`. It is written when a graph is loaded
(`own_edit: false`) and after every successful mutation in connected mode (`own_edit: true`,
under the identity the edit was made against). It names what the source looked like last, so
the next load can tell a version change from a different graph.

Alternative considered: store state by origin and keep the hash as a staleness check. Rejected:
two graphs served from one origin over time (a different `--graph`) would then share groups
silently, which the spec forbids; and existing keys would need a rewrite anyway.

### The decision is a pure function

`Persist.migrationFor : String -> String -> Dict String Value -> Migration` (source, identity,
stored) returns `NoMigration`, `Carry from` or `Offer [candidates]`:

1. state stored for `identity` (any of groups, tuning, edit log) → `NoMigration`;
2. lineage for `source` names `identity` → `NoMigration` (an offer declined earlier);
3. lineage names another identity with stored groups or tuning → `Carry` if `own_edit`, else
   `Offer [that identity]`;
4. no lineage, and the source is a server origin → `Offer` the identities with stored groups
   or tuning that no lineage claims (the keys written before this change), or `NoMigration`
   when there are none. A file source with no lineage gets `NoMigration`: the upgrade did not
   change a file's fingerprint.

`Persist.carryEntries from to stored` returns the groups and tuning entries re-keyed for `to`;
never the edit log. Both are unit-tested.

### Adoption reuses the load paths

Carrying or adopting writes the entries, then sets the panel's groups (validated against the
server's rules in remote mode, as on load) and the live and applied tuning from them, and
renders. The adopt dialog is a regular `Dialog` with one radio choice per candidate (group
count, tuning present, identity prefix); confirm adopts the chosen one, cancel closes. The
lineage was already written at load, so a declined offer is not repeated.

### The session sees its own writes

A helper persists a value and inserts it into `model.stored`. Every per-graph write goes
through it, so a reconnect in the same session reads what was written, not the start-up
snapshot. A mid-session replacement now also persists the carried tuning.

## Risks / Trade-offs

- [An edit by the Studio followed by an unrelated rebuild before the next load] → the state is
  carried automatically to a graph it was not made for. The notice names the carry; group
  queries are re-evaluated against the new graph, and the previous keys are still stored.
- [Unclaimed keys include file-mode fingerprints from before this change] → they are offered
  once to a source with no record, never applied without a choice.
- [Two tabs on the same origin] → last writer wins on the lineage record; at worst an offer
  is shown instead of a carry.
