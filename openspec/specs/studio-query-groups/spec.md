# studio-query-groups Specification

## Purpose
TBD - created by archiving change progressive-graph-interface. Update Purpose after archive.
## Requirements
### Requirement: Groups evaluated by the server in remote mode

In remote mode the groups panel SHALL take membership and counts from the Graphos group
endpoints over the whole graph: each group's total matches and effective (first-match-wins)
count, its effective count per community, and the winning group of each resident node. The
overview SHALL mark each community dot with the colour of the first group present in it. File
and legacy modes SHALL keep the local evaluation.

#### Scenario: Counts cover unloaded regions

- **WHEN** group "auth" matches 3,000 nodes of which 200 are resident
- **THEN** the panel shows 3,000, and the overview marks the communities that contain matches
  even if they were never drilled into

### Requirement: First match wins, hide and isolate

A node matching several groups SHALL take the colour of the first in panel order, and group
colours SHALL take precedence over community colours. Reordering SHALL re-colour. Hide SHALL
drop a group's members from the canvas; isolate SHALL keep only members of isolated groups,
conjunctively with the active facets.

#### Scenario: Reorder re-colours

- **WHEN** `fn_verifyToken` matches "auth" (first, orange) and "tests" (second, grey) and the
  user moves "tests" up
- **THEN** it renders grey

#### Scenario: Isolate and facet

- **WHEN** the user isolates "auth" with the `code` facet active
- **THEN** only resident nodes that are both "auth" members and code render

### Requirement: Group persistence and portability

Group sets SHALL persist in localStorage keyed by the graph hash, SHALL be carried over when the
hash changes, and SHALL export and import as the version-1 JSON document of the Graphos
`query-groups` capability. Connected to a server with a group store, the Studio SHALL offer to
load the server's set and to save the panel's set to it.

#### Scenario: Reload keeps the panel

- **WHEN** a user defines three groups and reloads
- **THEN** the three groups reappear in the same order with the same colours

### Requirement: Stored state follows a new version of the same graph

The Studio SHALL carry stored state to a new version of the same graph. This requirement refines "Group persistence and portability" (from `progressive-graph-interface`):
its carry-over "when the hash changes" applies as stated to a mid-session replacement of the
server's graph, where the panel itself is carried; across sessions, the carry-over SHALL follow
the rules below.

The Studio SHALL record, per source (a server origin, or a dropped file's name), the identity
it last loaded from that source, the identities it loaded before, and whether a successful edit
made by the Studio itself against the recorded identity is what changed it since. A late answer
to an edit made against an identity the source has already moved past MUST NOT mark any
identity as edited, and loading the recorded identity again (an undo, a no-op edit) SHALL clear
that mark. When a graph is loaded and no groups, tuning or edit log is stored for its
identity, the Studio SHALL:

- carry the groups and tuning stored for the source's previous identity to the new identity
  without asking, and say so, when that previous identity was left by the Studio's own
  successful edit;
- otherwise offer, in one dialog, to adopt the groups and tuning stored for the source's
  previous identity; for a server origin with no record, the offer lists the stored states
  no source claims. An identity is claimed once a source has loaded it, superseded it or
  adopted it; claims never expire. A source is asked at most once, because its record is
  written when it answers; other sources are still offered what nobody adopted. Each candidate SHALL show its group count and names, whether it has a tuning, and
  when it was last loaded when known; the most recently loaded candidate SHALL be preselected,
  and none when no candidate has a known time.

The source's record SHALL be updated only once the decision is settled: at once when there is
nothing to offer or the state was carried, or when the offer is answered. An offer that is not
answered (not shown, or the page closed) SHALL be made again at the next load. Declining SHALL
be remembered for that identity and the identity MUST NOT be offered again. Adopting MUST NOT
replace groups or tuning stored for the new identity in the meantime (by another tab or a
server set loaded while the dialog was open). The previous identity's stored state MUST remain
under its own key. The edit log MUST NOT be carried or adopted. A graph whose identity already
has stored state MUST load that state and MUST NOT be offered another.

#### Scenario: A relabel and a reconnect keep the groups

- **WHEN** a user connected to `http://localhost:8080` with three groups relabels a node, the
  server accepts it, and the user reloads the page and connects again
- **THEN** the three groups and the tuning are shown for the new graph hash, a notice says they
  were carried over from the previous version, and the previous hash's keys are still stored

#### Scenario: A late edit answer

- **WHEN** an edit's success arrives after the origin was already recorded under a newer hash
- **THEN** no identity is marked as edited by the Studio

#### Scenario: The graph changed by someone else

- **WHEN** the user connects to an origin whose previous hash has stored groups, the new hash
  has none, and the Studio made no edit since it last loaded the previous hash
- **THEN** a dialog offers to adopt the previous version's groups and tuning, and nothing is
  copied until the user adopts

#### Scenario: First connection after the Graphos upgrade

- **WHEN** the user connects to an origin the Studio has no record of, no migration decision
  was made yet, and groups are stored under a hash no source claims
- **THEN** the dialog lists that stored state with its group names, and adopting it shows those
  groups for the new hash

#### Scenario: An unchanged origin connected first

- **WHEN** the user first connects to an origin whose graph has stored state, then to another
  origin the Studio has no record of, with pre-upgrade groups stored under an unclaimed hash
- **THEN** the second origin is offered those groups

#### Scenario: Adopting one candidate leaves the others

- **WHEN** origin A adopts its pre-upgrade state, and origin B then connects with no record
- **THEN** B is offered its own pre-upgrade state and not A's

#### Scenario: Undo back to the edited version

- **WHEN** the Studio's edit moved the graph from h0, the edit is undone so the server is at h0
  again, the user loads h0, and the graph is later rebuilt elsewhere to h5
- **THEN** loading h5 offers h0's state instead of carrying it

#### Scenario: Declined offer

- **WHEN** the user declines the offer and later loads the same graph, even after loading
  another version of it in between
- **THEN** no offer is shown for that graph and its panel stays empty

#### Scenario: Offer not answered

- **WHEN** the page is closed while the offer is open
- **THEN** the next load of that graph makes the offer again

#### Scenario: Pending edits stay with their version

- **WHEN** state is carried or adopted from a previous identity that has a stored edit log
- **THEN** the edit log is not copied to the new identity

#### Scenario: Known identity

- **WHEN** a graph is loaded whose identity has stored groups
- **THEN** those groups are shown and no migration is offered

