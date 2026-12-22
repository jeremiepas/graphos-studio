## Context

CI installs Nix and runs `nix shell github:NixOS/nixpkgs/<rev>#...`. The issue offers a workflow-level `env` fed
from `devenv.yaml`/`devenv.lock`, or running tasks through `devenv`.

## Decisions

- **A step that writes `NIXPKGS_REV` to `$GITHUB_ENV`.** A workflow-level `env:` cannot read a file, so a literal there
  would only move the duplication. A step running `.scripts/nixpkgs-rev.sh` (a `sed` over `devenv.yaml`, failing on
  anything but a 40-character rev) needs no extra tool, runs before Nix is installed, and is the same two lines in
  both workflows. Running tasks through `devenv` was rejected: it adds a devenv install and a much larger closure to
  every run for a pin problem.
- **`devenv.yaml` is the source; `devenv.lock` is checked against it.** `devenv.lock` also holds the rev, but it is
  JSON with several inputs; the policy check asserts the lock matches the yaml instead of parsing it in CI.
- **The policy script is grep/awk, not a YAML parser.** It has no dependency, runs on the bare runner, and the
  workflows are plain block YAML. `CHECK_ROOT` lets it be pointed at a scratch tree to prove it fails.
- **`policy.yml` has no path filter**, so the check cannot be skipped by a change that touches only a workflow.
- Expansions are quoted in `run:` (`"github:NixOS/nixpkgs/${NIXPKGS_REV}#..."`) so actionlint's shellcheck is clean.

## Risks

`$GITHUB_ENV` is per job; a new job must repeat the step. The check fails a job that uses `NIXPKGS_REV` without
`nixpkgs-rev.sh` in the same file only, not per job.
