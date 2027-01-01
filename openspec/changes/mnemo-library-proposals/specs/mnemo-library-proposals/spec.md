## ADDED Requirements

### Requirement: The Backlog SHALL list the watched libraries and the library proposals of the selected space

The Backlog SHALL show a "Library refactorings" block read from `GET /api/library-proposals`, with the watched
libraries, their dependents and the count per status, then every proposal, the waiting ones first. The block MUST
NOT appear when the console answers `404` or the space watches no library and has no proposal, and MUST say the
proposals could not be read when the read failed.

#### Scenario: A proposal waits

- **WHEN** the console answers one watched library and one proposal with status `proposed`
- **THEN** the block names the library, its repository and its dependent, and shows the proposal's card with Approve and Refuse

#### Scenario: A console without the route

- **WHEN** the console answers `404` to `GET /api/library-proposals`
- **THEN** the Backlog shows no "Library refactorings" block

### Requirement: A proposal card SHALL show the release, the candidates and what was generated

A card SHALL name the library, the release version, the dependent, the generated summary, each candidate's file,
symbols, replacement, differences, risk and covering tests, and the generated OpenSpec change, dev workflow,
slices, branch and draft pull request. The release page and the pull request SHALL be links that open in a new tab
with `rel="noopener noreferrer"`, only when their address starts with `https://github.com/`; any other address is
text.

#### Scenario: A generated proposal

- **WHEN** a proposal has one candidate and a draft pull request
- **THEN** the card shows the candidate's file, symbols and replacement, and links the release page and the pull request

#### Scenario: A hostile address

- **WHEN** the release address is `https://github.com.evil.example/x`
- **THEN** it is shown as text and not linked

### Requirement: Approve SHALL need a name and SHALL be sent only by the form's button

Pressing Approve… SHALL open a form naming the dev workflow it starts and SHALL NOT send anything. The form's
Approve and start button SHALL be enabled only when the name is not blank and no request is in flight, and SHALL
post `{"by"}` to `/api/library-proposals/<id>/approve` with the session's CSRF token.

#### Scenario: No name

- **WHEN** the approve form is open with a blank name
- **THEN** Approve and start is disabled and nothing is sent

#### Scenario: Approved and started

- **WHEN** the console answers `200` with the proposal approved and started
- **THEN** the card says who approved it and that the dev workflow started, and offers no control

### Requirement: Refuse SHALL need a name and a reason

The Refuse form SHALL enable its button only when the name and the reason are not blank, and SHALL post
`{"by", "reason"}` to `/api/library-proposals/<id>/refuse` with the session's CSRF token. A refused card SHALL show
who refused it and why.

#### Scenario: No reason

- **WHEN** the person typed a name and no reason
- **THEN** the Refuse button is disabled and nothing is sent

### Requirement: An approval whose start failed SHALL stay waiting and offer to retry the start

When the console answers `502` with a proposal, the page SHALL keep the proposal waiting, keep the approve form
open with the console's words, and offer Retry the start…, which sends the approval again. Refuse SHALL NOT be
offered for an approved proposal.

#### Scenario: The start failed

- **WHEN** the console answers `502` with the proposal approved and not started
- **THEN** the card stays in To approve, says the approval is recorded and the workflow did not start, and offers Retry the start…

### Requirement: To approve SHALL list the library proposals that wait in every served space

The To approve page SHALL show the `library_proposals` member of `GET /api/approvals` that are still waiting, each
with its space, with the same card and actions, and SHALL NOT add them to the approvals count. A proposal decided
on the page SHALL leave the block at once, and the approvals and the Backlog SHALL be read again.

#### Scenario: A proposal waits in a space

- **WHEN** the approvals answer lists one library proposal of space `poc`
- **THEN** the page shows its card with the space, Approve and Refuse

#### Scenario: An older console

- **WHEN** the approvals answer has no `library_proposals` member
- **THEN** the page shows no library block and the approvals are unchanged

### Requirement: An abandoned run SHALL offer Resume

The run header SHALL show, for a run with status `abandoned`, the attempts its holder left running and the ones not
counted, a Resume button (disabled with the reason while a process holds the run) and the matching
`mnemo run --resume <run>` command.

#### Scenario: An abandoned run

- **WHEN** the shown run is `abandoned` with one attempt left running
- **THEN** the header names that attempt and offers Resume
