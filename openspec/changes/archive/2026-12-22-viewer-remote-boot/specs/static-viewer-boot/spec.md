## ADDED Requirements

### Requirement: Boot from an embedded or a remote payload

The static viewer SHALL boot from the payload inlined in `graph.html` when the document carries one. When the document carries none (remote mode), the viewer SHALL fetch the payload once and then boot exactly as from an inline payload, including restoring the position addressed by the URL hash.
- The URL is the one named by the document's `graphos-payload-api` meta, resolved against the document, defaulting to `api/payload`.
- A URL on another origin than the document's SHALL be refused without a request.
- The fetched payload SHALL be kept as the pipeline graph's payload, exactly as an inline one is, so leaving a view (selector or Back) returns to the pipeline graph without fetching it again.
- An address naming a view (`v=`) SHALL be handled only after the pipeline graph has booted: the view replaces the pipeline graph then, and the boot never overwrites it.

#### Scenario: Remote-mode document under graphos serve

- **WHEN** a remote-mode `graph.html` is opened from `graphos serve`
- **THEN** the viewer requests the named payload URL once and renders the Overview from the answer

#### Scenario: Deep link in remote mode

- **WHEN** a remote-mode document is opened with a hash addressing community 483 and node `mod_Auth`
- **THEN** once the payload has arrived, the viewer shows that community with the node's detail panel open, as an embedded document would

#### Scenario: Leaving a view in remote mode

- **WHEN** a view is opened over a remote-mode pipeline graph and the user goes Back
- **THEN** the pipeline graph comes back at its position with no second payload request

#### Scenario: View deep link in remote mode

- **WHEN** a remote-mode document is opened on an address naming a view
- **THEN** the pipeline graph boots first, and the view then replaces it at the addressed position

#### Scenario: Embedded document

- **WHEN** a document with an inline payload is opened, over `graphos serve` or `file://`
- **THEN** the viewer boots without any payload request

### Requirement: Explain a document that cannot boot

When the viewer cannot boot, it SHALL show the reason in place of the graph and SHALL NOT throw or leave an unhandled rejection.
- Remote document opened from `file://`: it SHALL send no request and SHALL say how to open the graph (`graphos serve`, or graphos-studio).
- Server unreachable, or HTTP 404: it SHALL say so and name the `--no-api` case.
- Other error status: it SHALL show the server's error and hint when the body is JSON, and the HTTP status otherwise.
- Body that does not parse: it SHALL say so in words.
- Answer that is not a graph payload: it SHALL say so.
- Payload that cannot be displayed (expanding or rendering it fails, embedded or remote): it SHALL say the graph could not be displayed.

#### Scenario: Remote document opened as a file

- **WHEN** a remote-mode `graph.html` is opened from `file://`
- **THEN** no request is made and the page explains that the graph must be opened through `graphos serve` or graphos-studio

#### Scenario: Graph above the server cap

- **WHEN** `graphos serve` answers the payload request with 413 and a JSON error and hint
- **THEN** the page shows that error and hint

#### Scenario: Graph that cannot be rendered

- **WHEN** the payload loads but rendering it throws
- **THEN** the page says the graph could not be displayed, and the view selector stays inert

#### Scenario: Server unreachable

- **WHEN** the payload request fails without a response
- **THEN** the page says graphos serve could not be reached and to check that its API is enabled
