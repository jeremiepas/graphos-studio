## Purpose

Show the issues agents propose in other repositories and let a person create or discard them from the node
inspector and the To approve page.

## ADDED Requirements

### Requirement: The node inspector SHALL list the proposed issues of the shown step run

The node inspector SHALL show a "Proposed issues" section for the shown step run, read from
`GET /api/step-runs/<key>/issue-proposals`, with for each proposal its repository, title, labels, evidence and
status and its body folded. The section MUST NOT appear when the step run has no proposal, and MUST say the
proposals could not be read when the read failed.

#### Scenario: A proposal waits

- **WHEN** the console answers one proposal with status `proposed`
- **THEN** the section shows its repository, title, labels and evidence, the body folded, and the Create and Discard actions

#### Scenario: No proposal

- **WHEN** the console answers an empty list
- **THEN** the inspector shows no "Proposed issues" section

### Requirement: Create SHALL show similar issues first and need an explicit create anyway

Pressing Create on a proposal SHALL open a form that reads `GET /api/issue-proposals/<id>/similar` and lists the
open issues it returns, and SHALL NOT send a creation. The creation SHALL be sent only by the form's button, with the
name typed by the person, and its body MUST carry `acknowledge_similar: true` only when the form listed similar
issues or could not read them, in which case the button says "Create anyway". A `409` with similar issues MUST
create nothing and SHALL return the form to that state.

#### Scenario: No similar issue

- **WHEN** the similar read answers an empty list and the person types a name and presses Create issue
- **THEN** the page posts `{"by": "<name>"}` to `/api/issue-proposals/<id>/create` with the session's CSRF token

#### Scenario: Similar issues

- **WHEN** the similar read answers one open issue
- **THEN** the form lists it with a link, and its button reads "Create anyway" and sends `acknowledge_similar: true`

#### Scenario: A 409 after the read

- **WHEN** the console answers `409` with `similar` to a creation without acknowledgement
- **THEN** the form lists those issues, nothing is shown as created, and the button reads "Create anyway"

### Requirement: Discard SHALL need a name and a reason

The Discard form SHALL enable its button only when the name and the reason are not blank, and SHALL post
`{"by", "reason"}` to `/api/issue-proposals/<id>/discard` with the session's CSRF token.

#### Scenario: No reason

- **WHEN** the person typed a name and no reason
- **THEN** the Discard button is disabled and nothing is sent

### Requirement: A decided proposal SHALL show its outcome, and links SHALL be GitHub addresses only

A created proposal SHALL show a link to its issue that opens in a new tab with `rel="noopener noreferrer"`, only when
the address starts with `https://github.com/`; any other address MUST be shown as text. A discarded proposal SHALL
show who discarded it and why. A decided proposal MUST offer no Create or Discard action.

#### Scenario: A created proposal

- **WHEN** the console answers a proposal `created` with `issue_url` `https://github.com/acme/lib/issues/7`
- **THEN** the card links that address in a new tab and offers no action

#### Scenario: A hostile address

- **WHEN** the address is `javascript:alert(1)` or `https://github.com.evil.example/x`
- **THEN** the card shows it as text and makes no link

### Requirement: The To approve page SHALL list the proposals that wait

The To approve page SHALL list the `issue_proposals` of `GET /api/approvals`, still `proposed`, of every served
space, with the cards and actions of the node inspector, and MUST NOT add them to the approvals count. A proposal
decided from the page SHALL leave the list at once and the approvals SHALL be read again.

#### Scenario: One proposal waits

- **WHEN** `issue_proposals` holds one proposal
- **THEN** the page lists it under the approvals with its space, and the count of approvals is unchanged

### Requirement: Nothing SHALL be created or discarded without a click

The studio MUST NOT send a create or a discard request except as the direct result of a person pressing the button
of the form of that proposal, and MUST NOT send one without a session CSRF token.

#### Scenario: Loading the page

- **WHEN** a step run or the To approve page is loaded with proposals that wait
- **THEN** no create or discard request is sent
