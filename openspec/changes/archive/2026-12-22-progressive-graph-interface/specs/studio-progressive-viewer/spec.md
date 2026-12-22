## ADDED Requirements

### Requirement: One payload interface, two implementations

The Studio SHALL read aggregates, community members and neighbourhoods through one payload
interface with an embedded implementation (the whole graph in memory: a dropped file or a legacy
full `/graph.json` fetch) and a remote implementation (slices of the Graphos `graph-slice-api`,
keyed by the graph hash). The embedded implementation MUST NOT issue any request and MUST render
as the Studio did before this change.

#### Scenario: Embedded mode is unchanged

- **WHEN** a `graph.json` is dropped on the Studio and the user navigates overview, community and
  node
- **THEN** no slice request is made and every member of a community is rendered

### Requirement: Aggregates-first remote boot

Connected to a server that serves `/api/slice/overview`, the Studio SHALL boot from that response
alone, SHALL fetch a community's pages only when the user drills into it and a node's
neighbourhood only when a node is selected, and MUST NOT request `/graph.json` or any other
full-graph resource.

#### Scenario: Boot on a large graph

- **WHEN** the user connects to `graphos serve` on a graph whose `graph.json` is 4.4 GB
- **THEN** the overview renders from the overview response, and no request of the session
  returns the full node or edge set

#### Scenario: Drill-down pages hubs-first

- **WHEN** the user drills into community 483 of 2,000 members and two pages of 400 have arrived
- **THEN** the drill-down shows the loaded members and "800 of 2,000 members loaded" with a
  control that fetches the next page

### Requirement: Deep links fetch the addressed slice

A deep link to a community or a node SHALL restore its position by fetching the overview, then
that community's first page, then the node's neighbourhood, and MUST NOT fetch any other
community. A node the server does not know SHALL degrade the position to its community with an
error.

#### Scenario: Fresh tab on a node

- **WHEN** `#/n/483/mod_Auth` is opened in a fresh tab in remote mode
- **THEN** the Studio requests the overview, community 483, and the neighbourhood of `mod_Auth`,
  and nothing else

### Requirement: Client memory budget

In remote mode the Studio SHALL keep the resident nodes within a budget by evicting whole slices,
least recently viewed first. It MUST NOT evict the current community, the selected node's
neighbourhood, or a node of the protection set (the selection and pinned nodes). An evicted
community SHALL render as its aggregate dot and SHALL be fetched again when the user returns.

#### Scenario: Eviction under budget pressure

- **WHEN** a user with a budget of 5,000 resident nodes has visited four communities of 2,000
  nodes each
- **THEN** the least recently viewed communities are evicted, the current community stays
  resident, and the resident nodes number at most 5,000

#### Scenario: Protected nodes survive

- **WHEN** eviction removes the community of the selected node
- **THEN** the selected node stays resident

### Requirement: Load state and graph replacement

Remote mode SHALL show the loaded fraction of the current community, an indicator while a slice
is in flight, resident communities distinctly from aggregate-only ones on the overview, and an
error toast with a retry when a slice request fails. When an answer carries a graph hash other
than the one the slices were fetched under, or a cursor is refused with 409, the Studio SHALL
drop every resident slice, reload the overview, keep the position and tell the user; it MUST NOT
merge an answer issued under a previous hash.

#### Scenario: The graph is replaced mid-session

- **WHEN** the server's graph is replaced and the next community page carries a new hash
- **THEN** the resident slices are dropped, the overview is reloaded, the current position is
  fetched again, and a notice says the graph changed
