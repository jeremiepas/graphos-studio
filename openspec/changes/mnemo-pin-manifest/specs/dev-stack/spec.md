## ADDED Requirements

### Requirement: Console API fixtures follow the pinned manifest

The studio SHALL check every fixture that copies a file published by the Mnemo console (`console-api/`
and `console-orchestrators/` of `mnemo/test/fixtures` at the pinned revision) as a byte copy: its sha256
SHALL equal the entry of the same name in the console API manifest recorded in `dev-stack/` for that
revision. The recorded manifest SHALL be the manifest at the pinned revision, and its `api_version` SHALL be
the version the Mnemo page expects. A failure SHALL name the file and the `api_version`. Fixtures written for
the studio (`provisional/`, hand-made answers) are not checked against the manifest.

#### Scenario: A copy drifts

- **WHEN** a copied fixture differs from the manifest entry of the same name
- **THEN** the fixture drift check fails and names the file, the `api_version` and the pinned revision

#### Scenario: The version moves

- **WHEN** the pin moves to a revision whose manifest has another `api_version`
- **THEN** the drift check fails until the expected version of the Mnemo page is changed too

#### Scenario: A console of another version

- **WHEN** `GET /api/session` answers an `api_version` other than the expected one
- **THEN** the Mnemo page shows a muted line naming both versions, and a session without `api_version` shows none
