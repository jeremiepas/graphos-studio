## ADDED Requirements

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
