#!/usr/bin/env bash
# Drift check for studio/tests/fixtures/graph.json (`studio-data-sources` 2.1).
#
# Elm tests cannot read files, so two copies of the contract fixture exist:
#   - the on-disk JSON (studio/tests/fixtures/graph.json): the human-editable
#     source of truth.
#   - the `fixtureJson` constant in studio/tests/Fixtures.elm: the embedded copy
#     the decoder round-trip test drives.
#
# This step fails when the two diverge, so an edited fixture without a matching
# constant (or vice-versa) is caught here rather than at runtime. Both sides are
# parsed and canonicalized (keys sorted, numbers normalized) before comparison,
# so key order and int-vs-float formatting never count as drift — only real
# data differences do.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR/.."   # into studio/

python3 - <<'PY'
import json
import re
import sys

FIX = "tests/fixtures/graph.json"
FIXTURES = "tests/Fixtures.elm"


def canonicalize(obj):
    if isinstance(obj, dict):
        return {k: canonicalize(obj[k]) for k in sorted(obj)}
    if isinstance(obj, list):
        return [canonicalize(v) for v in obj]
    if isinstance(obj, bool):
        return obj
    if isinstance(obj, (int, float)):
        return float(obj)
    return obj


fixture = canonicalize(json.load(open(FIX)))

text = open(FIXTURES).read()
m = re.search(
    r"\nfixtureJson : String\nfixtureJson =\n\s*\"\"\"(.*?)\"\"\"",
    text,
    re.S,
)
if not m:
    print("fixtureJson constant not found in Fixtures.elm", file=sys.stderr)
    sys.exit(2)

constant = canonicalize(json.loads(m.group(1)))

if fixture == constant:
    print("OK: graph.json matches Fixtures.fixtureJson")
else:
    print("DRIFT: graph.json != Fixtures.fixtureJson", file=sys.stderr)
    sys.exit(1)

# `mnemo-workbench` and `mnemo-orchestrator-view`: the console API fixtures and
# the recorded `mnemo orchestrate status --json` answers are copied into
# tests/Mnemo/fixtures/ and embedded in tests/Mnemo/Fixtures.elm, because
# elm-test cannot read files.
MNEMO_FIXTURES = "tests/Mnemo/Fixtures.elm"
mnemo = [
    ("session", "sessionJson"),
    ("runs", "runsJson"),
    ("run", "runJson"),
    ("graph", "graphJson"),
    ("step-run", "stepRunJson"),
    ("orchestrator/live", "orchestratorLiveJson"),
    ("orchestrator/gone", "orchestratorGoneJson"),
    ("orchestrator/never", "orchestratorNeverJson"),
    ("orchestrator/words-derived", "orchestratorWordsJson"),
    ("run-no-tokens", "runNoTokensJson"),
    ("runs-malformed", "runsMalformedJson"),
    ("runs-no-tokens", "runsNoTokensJson"),
    ("provisional/runs-with-params", "runsWithParamsJson"),
    ("session-mnemo", "sessionMnemoJson"),
    ("workflows", "workflowsJson"),
    ("start", "startJson"),
    ("start-busy", "startBusyJson"),
    ("start-launch-failed", "startLaunchFailedJson"),
    ("start-live-run", "startLiveRunJson"),
    ("start-malformed", "startMalformedJson"),
    ("start-no-csrf", "startNoCsrfJson"),
    ("start-not-imported", "startNotImportedJson"),
    ("start-not-startable", "startNotStartableJson"),
    ("start-parameter-missing", "startParameterMissingJson"),
    ("inbox", "inboxJson"),
    ("provisional/step-run-proposal", "stepRunProposalJson"),
    # `console-orchestrators-pin`: the files `console-orchestrators` emits
    # (`orchestrators`, `start`, `stop` and `beat-refused` are byte copies of
    # poc-graphos `mnemo/test/fixtures/console-orchestrators/`; the other three
    # are the answer of a running console and items built from its encoder).
    ("console-orchestrators/orchestrators", "orchestratorsJson"),
    ("console-orchestrators/orchestrators-real", "orchestratorsRealJson"),
    ("console-orchestrators/orchestrators-three-cases", "orchestratorsThreeCasesJson"),
    ("console-orchestrators/orchestrators-one-bad-item", "orchestratorsOneBadItemJson"),
    ("console-orchestrators/start", "writeStartJson"),
    ("console-orchestrators/stop", "writeStopJson"),
    ("console-orchestrators/beat-refused", "writeBeatRefusedJson"),
    # `mnemo-deliveries`: copies of the files `console-delivery` emits, merged
    # in `poc-graphos` (`console-delivery-pin`). The scenario data of
    # tests/Mnemo/DeliveryScenarios.elm is written by hand and not checked here.
    ("deliveries", "deliveriesJson"),
    ("delivery", "deliveryJson"),
    ("delivery-approve", "deliveryApproveJson"),
    ("delivery-approve-given", "deliveryApproveGivenJson"),
    ("delivery-approve-unknown", "deliveryApproveUnknownJson"),
    # `mnemo-step-run-actions`: the rerun answer (merged) and the step run with
    # `page` and `trace` (`console-step-run-links`, merged as poc-graphos #69).
    ("control-rerun", "controlRerunJson"),
    # `console-retry-note` (poc-graphos #121): the retry answer and its 409.
    ("control-retry", "controlRetryJson"),
    ("control-retry-refused", "controlRetryRefusedJson"),
    ("step-run-links", "stepRunLinksJson"),
    # `mnemo-node-view`: the trace route of `step-run-trace-route` (poc-graphos
    # #105), merged on poc-graphos origin/main.
    ("step-run-trace", "stepRunTraceJson"),
    ("step-run-trace-sizes", "stepRunTraceSizesJson"),
    # `mnemo-delivery-links-spaces`: copies of the files
    # `console-delivery-links-spaces` emits, merged as poc-graphos #70.
    ("delivery-pending", "deliveryPendingJson"),
    ("spaces", "spacesJson"),
    # `mnemo-node-chat`: the real files of poc-graphos `delegate-live-transcript`
    # (`mnemo-agent-without-wrapper`), and one hand-made answer, the `source:
    # none` one, that the console has no file for.
    ("step-run-transcript", "transcriptJson"),
    ("step-run-transcript-live", "transcriptLiveJson"),
    ("provisional/step-run-transcript-none", "transcriptNoneJson"),
    # `mnemo-config-editor-v2`: the `/api/config` answers of poc-graphos
    # `config-edit-in-place` (#122): `config*.json` are byte copies of
    # `mnemo/test/fixtures/console-api/config*.json`.
    # `mnemo-to-approve`: byte copy of poc-graphos
    # `mnemo/test/fixtures/console-api/approvals.json` (`console-approvals`, #116).
    ("console-approvals/approvals", "approvalsJson"),
    # `mnemo-backlog`: byte copy of poc-graphos
    # `mnemo/test/fixtures/console-api/workflow-backlog.json`
    # (`console-workflow-backlog`, #119). `start-malformed` above is the same
    # copy, refreshed: its message now names the optional `queue` key.
    ("console-backlog/workflow-backlog", "backlogJson"),
    # `mnemo-space-chat`: byte copy of poc-graphos
    # `mnemo/test/fixtures/console-api/chat-models.json` (`console-chat`, #125).
    # `chat-stream.txt` is text and is checked below, byte for byte.
    ("console-chat/chat-models", "chatModelsJson"),
    # `mnemo-trace-links`: byte copies of poc-graphos `console-trace-links` (#128):
    # the step run with ids (no Grafana template), the one with a template, and
    # `GET /api/trace/health`.
    ("console-trace/step-run", "consoleTraceStepRunJson"),
    ("console-trace/step-run-grafana", "consoleTraceStepRunGrafanaJson"),
    ("console-trace/trace-health", "traceHealthJson"),
    ("console-config/config", "consoleConfigJson"),
    ("console-config/config-preview", "configPreviewJson"),
    ("console-config/config-apply", "configApplyJson"),
    ("console-config/config-conflict", "configConflictJson"),
    ("console-config/config-invalid", "configInvalidJson"),
    ("console-config/config-refused", "configRefusedJson"),
    # Derived or hand-made answers, kept for the page tests: `records` has the
    # contract's shape over a richer configuration; the others are older-console
    # answers without `changed_paths` and the 400/503 handler messages.
    ("console-config/records", "configRecordsJson"),
    ("console-config/preview-two-scopes", "configPreviewTwoScopesJson"),
    ("console-config/preview-restart-none", "configPreviewRestartNoneJson"),
    ("console-config/refusal-unknown-path", "configRefusalUnknownPathJson"),
    ("console-config/apply-read-only", "configApplyReadOnlyJson"),
    ("console-config/apply-written-not-recorded", "configApplyWrittenNotRecordedJson"),
]

mnemo_text = open(MNEMO_FIXTURES).read()
for name, constant_name in mnemo:
    path = "tests/Mnemo/fixtures/" + name + ".json"
    on_disk = canonicalize(json.load(open(path)))
    match = re.search(
        r"\n" + constant_name + r" : String\n" + constant_name + r" =\n\s*\"\"\"(.*?)\"\"\"",
        mnemo_text,
        re.S,
    )
    if not match:
        print(constant_name + " constant not found in " + MNEMO_FIXTURES, file=sys.stderr)
        sys.exit(2)
    # An Elm string literal doubles a backslash: undo it before reading the JSON.
    embedded = canonicalize(json.loads(match.group(1).replace("\\\\", "\\")))
    if on_disk == embedded:
        print("OK: " + path + " matches " + constant_name)
    else:
        print("DRIFT: " + path + " != " + constant_name, file=sys.stderr)
        sys.exit(1)

# `mnemo-space-chat`: the Server-Sent Events fixture is text, not JSON, so it is
# compared byte for byte with its embedded copy.
STREAM_PATH = "tests/Mnemo/fixtures/console-chat/chat-stream.txt"
stream_match = re.search(
    r"\nchatStreamText : String\nchatStreamText =\n\s*\"\"\"(.*?)\"\"\"",
    mnemo_text,
    re.S,
)
if not stream_match:
    print("chatStreamText constant not found in " + MNEMO_FIXTURES, file=sys.stderr)
    sys.exit(2)
if open(STREAM_PATH, newline="").read() == stream_match.group(1).replace("\\\\", "\\"):
    print("OK: " + STREAM_PATH + " matches chatStreamText")
else:
    print("DRIFT: " + STREAM_PATH + " != chatStreamText", file=sys.stderr)
    sys.exit(1)
PY
