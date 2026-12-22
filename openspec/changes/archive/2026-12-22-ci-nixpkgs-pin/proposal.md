## Why

`devenv.yaml` pins nixpkgs to the revision that ships Elm 0.19.2, and CI must resolve `elmPackages` from that same
revision. `studio.yml` repeated the revision six times and `contract.yml` once, so a bump meant seven hand edits and a
missed one silently resolved another nixpkgs (an older pin shipped Elm 0.19.1 and broke every run). The header of
`studio.yml` also said the supply-chain check lives in the Graphos repository, so nothing here checked that
`uses:` stay SHA-pinned (issue #67).

## What Changes

- `.scripts/nixpkgs-rev.sh` prints the revision from `devenv.yaml`; each workflow runs it once after checkout, exports
  `NIXPKGS_REV` through `$GITHUB_ENV`, and every `nix shell` names `github:NixOS/nixpkgs/${NIXPKGS_REV}`.
- `.scripts/check-workflow-pinning.sh` (ported from the Graphos monorepo and extended) fails on an unpinned `uses:`,
  a missing top-level `permissions:`, `pull_request_target`, `${{ github.event.* }}` inside `run:`, a nixpkgs
  reference that is not `${NIXPKGS_REV}`, and a `devenv.lock` that does not lock the `devenv.yaml` pin.
- `.github/workflows/policy.yml` runs the check on every push and pull request to `main`, with no path filter.
- `contract.yml` also triggers on `devenv.yaml` and `.scripts/nixpkgs-rev.sh`; the `studio.yml` header no longer
  points at another repository.

Not in this change: Elm sources, a bump of the pin, running tasks through `devenv`.

## Capabilities

### New Capabilities

- `ci-workflow-policy`: where CI gets the nixpkgs revision and what the workflow policy check enforces.

### Modified Capabilities

None.

## Impact

`.github/workflows/`, `.scripts/`. No change to what the jobs build or test.
