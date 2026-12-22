## ADDED Requirements

### Requirement: The shown attempt and the retry panel stay readable

The status text of the shown attempt chip SHALL use the chip's own text colour, with a contrast of
at least 4.5:1 against the chip background in both themes. The Retry with a note panel SHALL span
the width of the node view, not the action rail.

#### Scenario: The shown attempt

- **WHEN** an attempt is shown
- **THEN** its status text is drawn in the colour of the chip's text, not the muted colour

#### Scenario: Retry with a note

- **WHEN** the person opens Retry with a note
- **THEN** the panel is rendered across the node view and the rail holds no retry panel

### Requirement: Retry with a note is one call to the console's retry route

Retry with a note SHALL send `POST /api/runs/<run>/retry` with `{by, step, note?}` and the CSRF header,
and nothing else: the console records the grant and launches the resume. A `409` SHALL be shown inline;
a `503` SHALL read "retry recorded, the launch failed: resume the run".

#### Scenario: A retry whose launch fails

- **WHEN** the console answers `503`
- **THEN** the panel says the retry is recorded and the person is to resume the run
