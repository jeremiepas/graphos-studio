## Context

See proposal.md for the problem. Stored state lives in localStorage under
`graphos-studio:{groups,tuning,editlog}:<identity>`; `public/ports.js` hands the whole snapshot
to Elm as `flags.stored` at start-up, and `persist` writes through a port. The identity is
`graph_hash` from `/api/slice/overview` (slices mode) or `Graph.fingerprint` of the body
(legacy connection, file mode). A mid-session replacement (`graphChanged`) already carries the
panel's groups to the new hash (`carryGroups`) and persists them; the carried tuning stayed in
memory only. `Api.mutate` answers `Ok ()` with no hash, so the new identity of an edited graph
is only known at the next overview or full fetch.

**Archive order.** The capabilities this change adds to (`studio-query-groups`,
`studio-live-tuning`) are introduced by the in-flight `progressive-graph-interface` change. This
change MUST be archived after it. Its groups requirement refines that change's unconditional
carry-over: unconditional for a mid-session replacement, by the rules below across sessions.

## Goals / Non-Goals

**Goals:**

- No stored groups or tuning are lost because the hash moved under them, whether the Studio's
  own edit or the Graphos upgrade moved it.
- Reuse across versions is explicit unless the Studio itself caused the change.
- A decision is made once, on what storage actually holds, and survives a closed tab.

**Non-Goals:**

- Keying storage by a stable identity (origin + path) instead of the hash: the hash keeps the
  corpus A/B isolation the `studio-data-sources` spec requires, and the server does not expose
  its output path.
- Carrying the edit log: its entries are pending edits made against one version.
- Garbage collection of old keys.

## Decisions

### A lineage record per source, with history

`graphos-studio:lineage:<source>` holds `{ hash, own_edit, history, seen }`, where `<source>` is
`origin:<url>` or `file:<name>`, `history` lists the identities the source had before (most
recent first, capped at 50) and `seen` is when it was last loaded (ms, from the flags' start-up
time, refreshed every minute; 0 means unknown and is shown as no time). A record without `history`/`seen` (written by the first version
of this branch) decodes with defaults.

Claims: a superseded or adopted identity gets `graphos-studio:claimed:<identity>` (and joins
the history, capped at 50 for display only). The per-identity key means no cap can ever make a
claimed identity unclaimed again. Loading the identity the lineage already names clears
`own_edit`: the graph came back to that version (undo, no-op edit), so a later change is not
the Studio's.

Alternative considered: store state by origin and keep the hash as a staleness check. Rejected:
two graphs served from one origin over time would share groups silently, which the spec
forbids; and existing keys would need a rewrite anyway.

### Decisions are pure functions; Main only writes what they return

In `Studio.Persist`, all unit-tested:

- `migrationFor source identity stored` → `NoMigration | Carry from | Offer ids`:
  1. state stored for `identity` (groups, tuning or edit log), or `declined:<identity>` set →
     `NoMigration`;
  2. lineage names `identity` → `NoMigration`;
  3. lineage names another identity with groups or tuning → `Carry` if `own_edit`, else
     `Offer [it]`;
  4. no lineage and a server origin → `Offer` the identities with groups or tuning that no
     source claims (a lineage's current identity or history, or a `claimed:` key); otherwise
     `NoMigration`.
- `settle {source, identity, now} (Settled | Adopted from | Declined) stored` → the writes:
  carried entries (only keys the identity does not have, and none at all if it has state), the
  declined mark, the claims for the superseded and adopted identities, and the advanced
  lineage (`own_edit` cleared).
- `ownEditWrites {source, base} stored` → the lineage with `own_edit` set, only when the
  lineage still names `base`; nothing for a version already moved past. With no lineage (an
  offer still pending) it writes nothing, so the pending offer is not hidden.
- `candidates stored ids` → group names, tuning, last-loaded time; sorted most recent first.

### Settlement timing

`migrateStoredState` settles at once for `NoMigration` and `Carry`. For `Offer` it only opens
the dialog; the lineage is written by `settle` when the dialog is answered (Adopt, Cancel or
Escape = decline). If a dialog is already open the offer is skipped and, nothing being written,
made at the next load. Adopt re-checks `hasState` at confirm time: state that arrived while the
dialog was open is kept and the offer settles as `Settled`. The OfferReplay path also settles
(its identity has state, so `NoMigration`).

Bounding the offer: superseded and adopted identities are claimed, so the unclaimed list only
holds keys from before lineage and shrinks as origins adopt them. Each source answers at most
once (its lineage is written on the answer); a declined identity is never offered again.
Another origin is still offered what nobody adopted, which is how a second project recovers its
own pre-upgrade keys. When the user cancels after another graph was loaded, only the decline is
written: the source's lineage belongs to that later load.

### Edits carry their own base

`MutateResult` carries `{ source, base }` captured when the mutation was sent. On `Ok`, the
Studio writes `ownEditWrites` on that source's lineage, even if the Studio has moved to another
source since (it is that source's key); `ownEditWrites` refuses a base the lineage has moved
past, so a late answer cannot mark a newer version.

### The session sees storage as it is

Every write goes through `storeValue`, which also updates `model.stored`. `ports.js` reports two
things on a new `storageChanged` port: `storage` events (another tab wrote or removed a Studio
key) and failed writes (`failed: true`, with what storage really holds for the key), so
`model.stored` never claims an unsaved value and a decision sees another tab's writes. A failed
write also raises an error toast, once per key while it is shown.

### Carried tuning goes through the live pipeline

Carried or adopted tuning is applied with `applyTuning` (effects on the canvas, page size,
budget, and persistence under the new identity), not just assigned.

## Risks / Trade-offs

- [An edit by the Studio followed by an unrelated rebuild before the next load] → the state is
  carried automatically to a graph it was not made for. The notice names the carry; group
  queries are re-evaluated against the new graph, and the previous keys are still stored.
- [Two tabs deciding at the same instant] → the `storage` event arrives asynchronously, so a
  narrow race remains; carried entries never replace keys already seen, and the losing write is
  at worst a duplicate of the same state.
- [Unclaimed keys include file-mode fingerprints from before this change] → offered once, with
  their group names, never applied without a choice.
