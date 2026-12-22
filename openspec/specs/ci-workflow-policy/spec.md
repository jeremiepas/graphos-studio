# ci-workflow-policy Specification

## Purpose
TBD - created by archiving change ci-nixpkgs-pin. Update Purpose after archive.
## Requirements
### Requirement: CI resolves the nixpkgs pin from devenv.yaml only

No workflow SHALL name a nixpkgs revision. Each workflow that runs `nix shell github:NixOS/nixpkgs` SHALL first set
`NIXPKGS_REV` from `.scripts/nixpkgs-rev.sh`, which reads the revision pinned in `devenv.yaml`, and SHALL use
`${NIXPKGS_REV}` in every reference. Bumping the pin SHALL need no workflow edit.

#### Scenario: Bumping the pin

- **WHEN** the revision in `devenv.yaml` and `devenv.lock` is changed
- **THEN** `studio.yml` and `contract.yml` resolve `elmPackages` from the new revision with no workflow edit

#### Scenario: A malformed pin

- **WHEN** `devenv.yaml` does not pin nixpkgs to a full 40-character revision
- **THEN** `.scripts/nixpkgs-rev.sh` exits non-zero and the job fails before any build

### Requirement: A workflow policy check runs on every push and pull request

`.scripts/check-workflow-pinning.sh` SHALL fail when a workflow has a `uses:` that is not a full 40-character SHA
(local `./` actions excepted), has no top-level `permissions:`, uses `pull_request_target`, interpolates
`${{ github.event.* }}` into a `run:` script, names a literal nixpkgs revision, or when `devenv.lock` does not lock the
`devenv.yaml` pin. `.github/workflows/policy.yml` SHALL run it on `push` and `pull_request` to `main` with no path
filter.

#### Scenario: An unpinned action

- **WHEN** a workflow uses `actions/checkout@v4`
- **THEN** the check names the file and line and exits non-zero

#### Scenario: A compliant tree

- **WHEN** every workflow is pinned and resolves nixpkgs through `NIXPKGS_REV`
- **THEN** the check prints OK and exits zero

