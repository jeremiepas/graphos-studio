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
  # deliveries.json, delivery.json and delivery-approve.json are the files of
  # console-delivery-links-spaces (merged as poc-graphos #70, 7b100d4), which
  # adds pull_requests and the summary fields.
  "deliveries.json:merged"
  "delivery.json:merged"
  "delivery-approve.json:merged"
  "delivery-approve-given.json:merged"
  "delivery-approve-unknown.json:merged"
  # mnemo-step-run-actions. A third field names the source file when the copy
  # is kept under another name.
  "control-rerun.json:merged"
  "control-cancel.json:merged"
  # console-retry-note (poc-graphos #121).
  "control-retry.json:merged"
  "control-retry-refused.json:merged"
  "control-resume.json:merged"
  "run-held.json:merged"
  "run-graph.json:merged"
  "step-run-trace.json:merged"
  "step-run-trace-sizes.json:merged"
  "step-run-links.json:merged:step-run.json"
  # console-delivery-links-spaces (merged as poc-graphos #70, 7b100d4): the
  # board an approval summary reads, and every space. A third column, when
  # given, names the source file when it is named otherwise.
  "delivery-pending.json:merged"
  "spaces.json:merged"
  # mnemo-agent-without-wrapper 1.2: the real transcript answers of
  # `delegate-live-transcript` (poc-graphos #106).
  "step-run-transcript.json:merged"
  "step-run-transcript-live.json:merged"
  "provisional/step-run-transcript-none.json:written-here"
  # mnemo-trace-links: console-trace-links (poc-graphos #128).
  "console-trace/step-run.json:merged:step-run.json"
  "console-trace/step-run-grafana.json:merged:step-run-grafana.json"
  "console-trace/trace-health.json:merged:trace-health.json"
  # mnemo-issue-proposals: issue-proposals (poc-graphos #131).
  "console-issue-proposals/issue-proposals.json:merged:issue-proposals.json"
  "console-issue-proposals/step-run-issue-proposals.json:merged:step-run-issue-proposals.json"
  "console-issue-proposals/issue-proposal-similar.json:merged:issue-proposal-similar.json"
  "console-issue-proposals/issue-proposal-created.json:merged:issue-proposal-created.json"
  "console-issue-proposals/issue-proposal-decided.json:merged:issue-proposal-decided.json"
  "console-issue-proposals/issue-proposal-create-similar.json:merged:issue-proposal-create-similar.json"
  "console-issue-proposals/issue-proposal-discarded.json:merged:issue-proposal-discarded.json"
  "console-issue-proposals/approvals-issue-proposals.json:merged:approvals-issue-proposals.json"
  # mnemo-library-proposals: library-refactor-proposals (poc-graphos #141).
  "console-library-proposals/library-proposals.json:merged:library-proposals.json"
  "console-library-proposals/library-proposal-approved.json:merged:library-proposal-approved.json"
  "console-library-proposals/library-proposal-decided.json:merged:library-proposal-decided.json"
  "console-library-proposals/library-proposal-refused.json:merged:library-proposal-refused.json"
  "console-library-proposals/approvals-library-proposals.json:merged:approvals-library-proposals.json"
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
