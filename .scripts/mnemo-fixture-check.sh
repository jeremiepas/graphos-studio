#!/usr/bin/env bash
# `mnemo-new-proposal` 1.2: the console-start-run fixtures are copied byte for
# byte from poc-graphos `mnemo/test/fixtures/console-api/` into
# tests/Mnemo/fixtures/. This step names every copied file, says which ones are
# still provisional (the change is not merged on origin/main yet), and, when a
# poc-graphos checkout is given, fails when the copy no longer matches its
# source.
#
# POC_GRAPHOS_DIR (or a sibling ../poc-graphos) is optional: CI has no second
# checkout, so the byte comparison is skipped there and the names are printed
# from the copy. The embedded constants are checked by
# `.scripts/fixture-drift-check.sh` either way.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR/.."

FIXTURES="tests/Mnemo/fixtures"
SOURCE_SUBDIR="mnemo/test/fixtures/console-api"

# Files copied from console-start-run (the start and its refusals) and the
# inbox the thread reads. The last column says whether the file is on
# poc-graphos origin/main today.
COPIED=(
  "workflows.json:provisional"
  "start.json:provisional"
  "start-busy.json:provisional"
  "start-launch-failed.json:provisional"
  "start-live-run.json:provisional"
  "start-malformed.json:provisional"
  "start-no-csrf.json:provisional"
  "start-not-imported.json:provisional"
  "start-not-startable.json:provisional"
  "start-parameter-missing.json:provisional"
  "inbox.json:merged"
  "provisional/step-run-proposal.json:written-here"
  # console-delivery (merged as poc-graphos #68, pinned by console-delivery-pin).
  # deliveries.json, delivery.json and delivery-approve.json are copied from
  # console-delivery-links-spaces (poc-graphos #70, not merged yet), which adds
  # pull_requests and the summary fields: provisional until #70 lands.
  "deliveries.json:provisional"
  "delivery.json:provisional"
  "delivery-approve.json:provisional"
  "delivery-approve-given.json:merged"
  "delivery-approve-unknown.json:merged"
  # console-delivery-links-spaces (poc-graphos #70, not merged yet): the
  # pull request links, the board an approval summary reads, and every space.
  # The third column is the source file when it is named otherwise.
  "provisional/delivery-links/delivery-pending.json:provisional:delivery-pending.json"
  "provisional/spaces/spaces.json:provisional:spaces.json"
)

source_dir="${POC_GRAPHOS_DIR:-}"
if [ -z "$source_dir" ] && [ -d "../poc-graphos/$SOURCE_SUBDIR" ]; then
  source_dir="../poc-graphos"
fi

status=0
for entry in "${COPIED[@]}"; do
  file="${entry%%:*}"
  rest="${entry#*:}"
  state="${rest%%:*}"
  source_file="$file"
  if [ "$rest" != "$state" ]; then
    source_file="${rest#*:}"
  fi
  path="$FIXTURES/$file"
  if [ ! -f "$path" ]; then
    echo "MISSING: $path" >&2
    status=1
    continue
  fi
  digest="$(sha256sum "$path" | cut -d' ' -f1)"
  echo "copied $file ($state) sha256=$digest"
  if [ "$state" = "written-here" ]; then
    echo "  written here, not copied: no source to compare"
    continue
  fi
  if [ -n "$source_dir" ] && [ -f "$source_dir/$SOURCE_SUBDIR/$source_file" ]; then
    if cmp -s "$path" "$source_dir/$SOURCE_SUBDIR/$source_file"; then
      echo "  matches $source_dir/$SOURCE_SUBDIR/$source_file"
    else
      echo "DRIFT: $path differs from $source_dir/$SOURCE_SUBDIR/$source_file" >&2
      status=1
    fi
  else
    echo "  no source checkout: the copy is not compared byte for byte here"
  fi
done

exit "$status"
