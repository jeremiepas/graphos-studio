# studio-live-tuning Specification

## Purpose
TBD - created by archiving change progressive-graph-interface. Update Purpose after archive.
## Requirements
### Requirement: Live tuning panel

The Studio SHALL offer a tuning panel whose physics parameters (central gravity, link distance,
repulsion, physics on or off) and visual parameters (node size by degree, label threshold, edge
opacity, arrows) apply to the running network without a reload, a re-mount or a loss of the
selection.

#### Scenario: Link distance on a drill-down

- **WHEN** the user moves the link-distance slider on a rendered drill-down
- **THEN** the layout adjusts and the selected node stays selected

### Requirement: Budget parameters

The panel SHALL expose the community page size (bounded by the server cap, with the effective
size shown when the server capped it), the resident-node budget and the drill-down render cap.
A new page size SHALL apply to the next request; lowering the budget below the resident count
SHALL evict.

#### Scenario: Page size applies to the next fetch

- **WHEN** the user raises the page size from 200 to 500
- **THEN** the next community request asks for 500 and resident pages are kept

### Requirement: Defaults, reset and persistence

The defaults SHALL equal the constants the Studio used before this change, so an untouched panel
changes nothing. Reset SHALL restore them. The tuning SHALL persist in localStorage keyed by the
graph hash and SHALL apply from the first render after a reload.

#### Scenario: Reset

- **WHEN** the user clicks reset after tuning
- **THEN** every parameter returns to its default and the canvas reflects it

### Requirement: Carried tuning is stored under the new identity

The Studio SHALL store carried tuning under the new identity. When the tuning is carried to a new graph identity (a mid-session replacement of the server's
graph, or the migration of stored state to a new version of the same graph), the Studio SHALL
apply it to the running canvas and the next requests as a tuning change would, and SHALL store
it under the new identity, so it applies from the first render after a reload.

#### Scenario: Replacement then reload

- **WHEN** the server's graph is replaced mid-session after the user set a page size of 800,
  and the user reloads and connects again
- **THEN** the page size is 800

#### Scenario: Adopted tuning applies at once

- **WHEN** the user adopts a previous version's tuning with a page size of 800
- **THEN** the next community request asks for 800 without a reload

