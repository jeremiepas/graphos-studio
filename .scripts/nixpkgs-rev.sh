#!/usr/bin/env bash
# Prints the nixpkgs revision pinned in devenv.yaml (the Elm 0.19.2 pin), the
# single source CI resolves `elmPackages` from. Workflows run:
#   echo "NIXPKGS_REV=$(.scripts/nixpkgs-rev.sh)" >> "$GITHUB_ENV"
# and name `github:NixOS/nixpkgs/${NIXPKGS_REV}#...`. Bumping the pin is a
# devenv.yaml (plus devenv.lock) change; no workflow edit.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

rev=$(sed -nE 's|^[[:space:]]*url:[[:space:]]*github:NixOS/nixpkgs/([0-9a-f]{40})[[:space:]]*$|\1|p' "${REPO}/devenv.yaml")

if [[ ! "${rev}" =~ ^[0-9a-f]{40}$ ]]; then
  echo "nixpkgs-rev: devenv.yaml does not pin nixpkgs to a full 40-character revision" >&2
  exit 1
fi

printf '%s\n' "${rev}"
