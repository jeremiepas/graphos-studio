## Why

The Studio stores groups, tuning and the edit log under `graphos-studio:<artifact>:<identity>`,
where the identity is the server's `graph_hash` (connected mode) or a content fingerprint (file
mode, legacy connection). Graphos jeremiepas/Graphos#379 makes `graph_hash` cover labels, kinds,
communities and edge relations/weights, so every stored key is orphaned once after the Graphos
upgrade, and the Studio's own Relabel/Retype edits now change the hash: after an edit and a
reconnect, that graph's groups and tuning are no longer found (#34). The Graphos
`studio-data-sources` spec asks for an explicit migration flow rather than implicit reuse.

## What Changes

- The Studio remembers, per source (a server origin, or a file name), the last identity it
  loaded from it, the identities before it, when it last loaded it, and whether the Studio's
  own successful edit made against it is what moved it on.
- When a graph is loaded and nothing is stored for its identity:
  - if the previous identity of the same source was left by the Studio's own successful edit,
    its groups and tuning are carried over to the new identity automatically and the user is
    told;
  - otherwise, if the previous identity of the same source has stored groups or tuning, the
    Studio offers to adopt them (one dialog, adopt or keep empty);
  - for a server origin the Studio has no record of (the first connection after the upgrade),
    it offers the stored states no source claims (loaded, superseded or adopted by a source),
    so each origin can adopt its orphaned keys; a source is asked once.
- The source's record is written only once the decision is settled (nothing to offer, carried,
  adopted or declined); an unanswered offer is made again. A decline is remembered per identity.
- Adopting never replaces state the new identity got meanwhile (another tab, a server set).
- Storage changes made by other tabs (`storage` event) and failed writes reach the Studio's view
  of storage, so decisions are made on what storage holds.
- Adopting copies the groups and tuning under the new key; the previous identity's keys stay
  stored. The edit log is never carried: its pending edits were made against the previous
  version (`studio-data-sources`: no pending edit applies to another hash).
- A mid-session graph replacement already carries the panel's groups and tuning; the carried
  tuning is now also stored under the new hash, so it survives a reload.
- What the Studio stores in a session is visible to its later reads in the same session
  (reconnecting no longer reads the snapshot taken at start-up).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `studio-query-groups`: adds the migration of stored groups (and tuning) to a new identity of
  the same source — automatic after the Studio's own edit, offered otherwise, never for the edit
  log.
- `studio-live-tuning`: adds that a carried or adopted tuning is stored under the new identity.

Both capabilities are introduced by the in-flight `progressive-graph-interface` change. The
deltas are written as ADDED and **this change MUST be archived after
`progressive-graph-interface`**. The groups requirement refines that change's unconditional
"SHALL be carried over when the hash changes": the unconditional carry stays for a mid-session
replacement; across sessions the new requirement's rules apply.

## Impact

- `src/Studio/Persist.elm`: lineage record per source, migration decision, carry entries.
- `src/Main.elm`: settlement at load and on the dialog's answer, own-edit record carried on the
  mutation message, adopt dialog, store writes mirrored into the session's view of storage.
- `public/ports.js`: start-up time in the flags; `storage` events and failed writes reported on
  a new `storageChanged` port.
- `tests/PersistTest.elm`: migration decisions and carried entries.
- localStorage gains `graphos-studio:lineage:<source>`, `graphos-studio:declined:<identity>` and
  `graphos-studio:claimed:<identity>` keys; existing keys are read unchanged.
- No change to Graphos or to the wire contract.
