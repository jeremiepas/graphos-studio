## ADDED Requirements

### Requirement: Boot from an embedded or a remote payload

The static viewer SHALL boot from the payload inlined in `graph.html` when the document carries one. When the document carries none (remote mode), the viewer SHALL fetch the payload once, from the URL named by the document's `graphos-payload-api` meta, relative to the document, defaulting to `api/payload`. It SHALL then boot exactly as from an inline payload, including restoring the position addressed by the URL hash. The viewer SHALL keep no reference to the fetched payload's node and edge arrays once it has indexed them.

#### Scenario: Remote-mode document under graphos serve

- **WHEN** a remote-mode `graph.html` is opened from `graphos serve`
- **THEN** the viewer requests the named payload URL once and renders the Overview from the answer

#### Scenario: Deep link in remote mode

- **WHEN** a remote-mode document is opened with a hash addressing community 483 and node `mod_Auth`
- **THEN** once the payload has arrived, the viewer shows that community with the node's detail panel open, as an embedded document would

#### Scenario: Embedded document

- **WHEN** a document with an inline payload is opened, over `graphos serve` or `file://`
- **THEN** the viewer boots without any payload request

### Requirement: Explain a remote document that cannot boot

When a remote-mode document cannot boot, the viewer SHALL show the reason in place of the graph and SHALL NOT throw.
- Opened from `file://`: it SHALL send no request and SHALL say how to open the graph (`graphos serve`, or graphos-studio).
- Server unreachable: it SHALL say so.
- Error status: it SHALL show the server's error and hint when the body is JSON, and the HTTP status otherwise.
- Answer is not a graph payload: it SHALL say so.

#### Scenario: Remote document opened as a file

- **WHEN** a remote-mode `graph.html` is opened from `file://`
- **THEN** no request is made and the page explains that the graph must be opened through `graphos serve` or graphos-studio

#### Scenario: Graph above the server cap

- **WHEN** `graphos serve` answers the payload request with 413 and a JSON error and hint
- **THEN** the page shows that error and hint

#### Scenario: Server unreachable

- **WHEN** the payload request fails without a response
- **THEN** the page says graphos serve could not be reached and to check that its API is enabled
