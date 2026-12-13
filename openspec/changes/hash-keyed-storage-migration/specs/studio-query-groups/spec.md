## ADDED Requirements

### Requirement: Stored state follows a new version of the same graph

The Studio SHALL record, per source (a server origin, or a dropped file's name), the identity
it last loaded from that source and whether a successful edit made by the Studio itself is
what changed it since. When a graph is loaded and no groups, tuning or edit log is stored for
its identity, the Studio SHALL:

- carry the groups and tuning stored for the source's previous identity to the new identity
  without asking, and say so, when that previous identity was left by the Studio's own
  successful edit;
- otherwise offer, in one dialog, to adopt the groups and tuning stored for the source's
  previous identity, or, for a server origin with no record, those stored for identities no
  source claims; adopting copies them under the new identity, declining leaves the new identity empty
  and the offer is not repeated for it.

The previous identity's stored state MUST remain under its own key. The edit log MUST NOT be
carried or adopted. A graph whose identity already has stored state MUST load that state and
MUST NOT be offered another.

#### Scenario: A relabel and a reconnect keep the groups

- **WHEN** a user connected to `http://localhost:8080` with three groups relabels a node, the
  server accepts it, and the user reloads the page and connects again
- **THEN** the three groups and the tuning are shown for the new graph hash, a notice says they
  were carried over from the previous version, and the previous hash's keys are still stored

#### Scenario: The graph changed by someone else

- **WHEN** the user connects to an origin whose previous hash has stored groups, the new hash
  has none, and the Studio made no edit since it last loaded the previous hash
- **THEN** a dialog offers to adopt the previous version's groups and tuning, and nothing is
  copied until the user adopts

#### Scenario: First connection after the Graphos upgrade

- **WHEN** the user connects to an origin the Studio has no record of, and groups are stored
  under a hash no source claims
- **THEN** the dialog lists that stored state with its group count, and adopting it shows those
  groups for the new hash

#### Scenario: Declined offer

- **WHEN** the user declines the offer and later reconnects to the same graph
- **THEN** no offer is shown and the panel stays empty

#### Scenario: Pending edits stay with their version

- **WHEN** state is carried or adopted from a previous identity that has a stored edit log
- **THEN** the edit log is not copied to the new identity

#### Scenario: Known identity

- **WHEN** a graph is loaded whose identity has stored groups
- **THEN** those groups are shown and no migration is offered
