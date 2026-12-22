## 1. One source for the pin

- [x] 1.1 Add `.scripts/nixpkgs-rev.sh`. Verify: it prints the `devenv.yaml` revision.
- [x] 1.2 Resolve `NIXPKGS_REV` once per workflow and use it in the six `studio.yml` and one `contract.yml` references.
  Verify: no 40-character nixpkgs revision remains under `.github/workflows/`.

## 2. Policy check

- [x] 2.1 Port `.scripts/check-workflow-pinning.sh` with the extra rules. Verify: it passes on the tree and fails on a
  scratch copy with an unpinned `uses:`, `pull_request_target`, `github.event` in `run:` and a literal rev.
- [x] 2.2 Add `.github/workflows/policy.yml` and update the `studio.yml` header. Verify: `actionlint` and `shellcheck` clean.
