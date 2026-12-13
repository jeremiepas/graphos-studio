## ADDED Requirements

### Requirement: Carried tuning is stored under the new identity

When the tuning is carried to a new graph identity (a mid-session replacement of the server's
graph, or the migration of stored state to a new version of the same graph), the Studio SHALL
store it under the new identity, so it applies from the first render after a reload.

#### Scenario: Replacement then reload

- **WHEN** the server's graph is replaced mid-session after the user set a page size of 800,
  and the user reloads and connects again
- **THEN** the page size is 800
