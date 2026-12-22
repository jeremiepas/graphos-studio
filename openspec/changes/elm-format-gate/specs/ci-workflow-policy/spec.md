## ADDED Requirements

### Requirement: CI fails when an Elm source is not elm-format clean

`.github/workflows/studio.yml` SHALL run `elm-format --validate --elm-version=0.19 src tests` with the elm-format of the pinned nixpkgs (`${NIXPKGS_REV}`), and the job SHALL fail when any file under `src` or `tests` would be changed by elm-format. `studio:ci` SHALL run the same check.

#### Scenario: An unformatted Elm file

- **WHEN** a pull request changes an Elm file under `src` or `tests` so that `elm-format` would rewrite it
- **THEN** the "Format (elm-format --validate)" step fails and lists the file

#### Scenario: A clean checkout

- **WHEN** `elm-format --validate --elm-version=0.19 src tests` runs on `main`
- **THEN** it exits 0
