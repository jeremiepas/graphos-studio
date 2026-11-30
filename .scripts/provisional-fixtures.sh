#!/usr/bin/env bash
# `mnemo-heartbeats-view` 1.2: a fixture written by hand, from the text of a
# contract, is not a measured shape. This step prints the provisional fixture
# files this branch adds or changes under tests/Mnemo/fixtures/provisional/ so
# nobody takes one for an emitted file. It never fails the build.
#
# On `main` (HEAD equal to origin/main) it prints nothing; on a branch it names
# every provisional fixture the branch touches. A shallow checkout without
# origin/main falls back to listing the whole provisional tree.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR/.."

base="${PROVISIONAL_BASE:-origin/main}"
files=""
if git rev-parse --verify --quiet "$base" >/dev/null; then
  files=$(
    {
      git diff --name-only --diff-filter=ACMR "$base"... -- tests/Mnemo/fixtures/provisional
      git ls-files --others --exclude-standard -- tests/Mnemo/fixtures/provisional
    } | sort -u
  )
fi

if [ -n "$files" ]; then
  echo "Provisional Mnemo fixtures (not measured from an emitted console answer):"
  printf '%s\n' "$files"
else
  echo "No provisional Mnemo fixture is added by this branch."
fi
