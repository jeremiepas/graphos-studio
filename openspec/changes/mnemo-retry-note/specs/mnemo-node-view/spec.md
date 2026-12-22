## ADDED Requirements

### Requirement: Retry with a note gives a failed step another attempt that is told the note

A node whose step is `failed` in a `failed` run SHALL offer *Retry with a note* in the rail. Its
panel SHALL show the step run's failure reason and the last lines of its log, a name field and an
optional multi-line note, and SHALL be disabled with the reason while the run is held by a process
or no name is typed. Sending SHALL post `by`, `step` and the trimmed note (omitted when empty) to
`POST /runs/<run>/retry` with the session's `X-CSRF-Token`, and, only after the console granted it,
post `{"by"}` to `POST /api/runs/<run>/resume`, then read the run, its graph, the run list and the
step run again. A node whose step did not fail, or a run that did not fail, MUST NOT offer it.

#### Scenario: Retry a failed step with a note

- **WHEN** a person types a name and a note on failed step `b` of a failed run and presses *Retry
  and resume*
- **THEN** the page posts the retry with `by`, `step=b` and the note, then the resume, and shows the
  run the console answered

#### Scenario: Retry without a note

- **WHEN** the note is empty
- **THEN** the retry body has no `note` field and behaves as a plain retry

#### Scenario: A passed step

- **WHEN** the step is `passed`
- **THEN** the rail offers no *Retry with a note*

### Requirement: A refused retry is shown inline and writes nothing more

When the console refuses the retry, the page SHALL show the console's status and reason beside the
control, SHALL NOT send the resume and MUST keep the run, graph and attempts as they were. When
the retry is granted but the resume is refused, the page SHALL say that the retry is recorded and
that the resume was refused, with the console's reason.

#### Scenario: A step that did not fail

- **WHEN** the console answers `409` with `{"error": "..."}`
- **THEN** the panel shows *The console refused the retry (HTTP 409)* and the reason, and no resume
  is sent

#### Scenario: A resume refused after a recorded retry

- **WHEN** the retry is granted and the resume answers `409`
- **THEN** the panel says the retry is recorded but resuming the run was refused, with the reason
