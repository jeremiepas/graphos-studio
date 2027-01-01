module Mnemo.Fixtures exposing
    ( approvalsIssueProposalsJson
    , approvalsJson
    , approvalsLibraryProposalsJson
    , backlogJson
    , chatModelsJson
    , chatStreamText
    , configApplyJson
    , configApplyReadOnlyJson
    , configApplyWrittenNotRecordedJson
    , configConflictJson
    , configInvalidJson
    , configPreviewJson
    , configPreviewRestartNoneJson
    , configPreviewTwoScopesJson
    , configRecordsJson
    , configRefusalUnknownPathJson
    , configRefusedJson
    , configSpaceApplyJson
    , configSpaceJson
    , configSpaceNoneJson
    , configSpaceRefusedJson
    , consoleConfigJson
    , consoleTraceStepRunGrafanaJson
    , consoleTraceStepRunJson
    , controlCancelJson
    , controlRerunJson
    , controlResumeJson
    , controlRetryJson
    , controlRetryRefusedJson
    , deliveriesJson
    , deliveryApproveGivenJson
    , deliveryApproveJson
    , deliveryApproveUnknownJson
    , deliveryJson
    , deliveryPendingJson
    , graphJson
    , inboxJson
    , issueProposalCreateSimilarJson
    , issueProposalCreatedJson
    , issueProposalDecidedJson
    , issueProposalDiscardedJson
    , issueProposalSimilarJson
    , issueProposalsJson
    , libraryProposalApprovedJson
    , libraryProposalDecidedJson
    , libraryProposalRefusedJson
    , libraryProposalsJson
    , orchestratorGoneJson
    , orchestratorLiveJson
    , orchestratorNeverJson
    , orchestratorWordsJson
    , orchestratorsJson
    , orchestratorsOneBadItemJson
    , orchestratorsRealJson
    , orchestratorsThreeCasesJson
    , proposalJson
    , runGraphJson
    , runHeldJson
    , runJson
    , runNoTokensJson
    , runsJson
    , runsMalformedJson
    , runsNoTokensJson
    , runsWithParamsJson
    , sessionJson
    , sessionMnemoJson
    , spacesJson
    , startBusyJson
    , startJson
    , startLaunchFailedJson
    , startLiveRunJson
    , startMalformedJson
    , startNoCsrfJson
    , startNotImportedJson
    , startNotStartableJson
    , startParameterMissingJson
    , stepRunIssueProposalsJson
    , stepRunJson
    , stepRunLinksJson
    , stepRunProposalJson
    , stepRunTraceJson
    , stepRunTraceSizesJson
    , traceHealthJson
    , transcriptJson
    , transcriptLiveJson
    , transcriptNoneJson
    , workflowsJson
    , writeBeatRefusedJson
    , writeStartJson
    , writeStopJson
    )

{-| The five console API fixtures, copied from the `console-api` and
`console-spaces` contract. The JSON lives in `tests/Mnemo/fixtures/`; these
constants are the copy `elm-test` can read. `.scripts/fixture-drift-check.sh`
fails when the two diverge.
-}


sessionJson : String
sessionJson =
    """
{
  "api_version": 6,
  "space": "console",
  "spaces": ["console", "graphos-studio"],
  "csrf": "csrf-token-of-the-session",
  "poll": 2,
  "digest": "9f2c1a7e"
}
"""


runsJson : String
runsJson =
    """
{
  "runs": [
    {
      "key": "run|console|r1",
      "workflow": "dev-plan",
      "status": "running",
      "started": "2026-11-26T09:00:00Z",
      "ended": null,
      "stopped_by": null,
      "step_runs": 3,
      "waiting": 1,
      "tokens": { "card": 1200, "prompt": 3400 }
    },
    {
      "key": "run|console|r2",
      "workflow": "dev-plan",
      "status": "passed",
      "started": "2026-11-26T08:00:00Z",
      "ended": "2026-11-26T08:24:00Z",
      "stopped_by": null,
      "step_runs": 4,
      "waiting": 0,
      "tokens": { "card": 800, "prompt": 2100 }
    },
    {
      "key": "run|console|r3",
      "workflow": "release",
      "status": "waiting",
      "started": "2026-11-26T07:30:00Z",
      "ended": null,
      "stopped_by": null,
      "step_runs": 1,
      "waiting": 1,
      "tokens": { "card": 0, "prompt": 0 }
    }
  ],
  "digest": "3b7d0c11"
}
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/runs-with-params.json`:
the runs above, one `openspec-release` run carrying its `change` parameter.
-}
runsWithParamsJson : String
runsWithParamsJson =
    """
{
  "runs": [
    {
      "key": "run|console|r1",
      "workflow": "dev-plan",
      "status": "running",
      "started": "2026-11-26T09:00:00Z",
      "ended": null,
      "stopped_by": null,
      "step_runs": 3,
      "waiting": 1,
      "tokens": { "card": 1200, "prompt": 3400 }
    },
    {
      "key": "run|console|r2",
      "workflow": "dev-plan",
      "status": "passed",
      "started": "2026-11-26T08:00:00Z",
      "ended": "2026-11-26T08:24:00Z",
      "stopped_by": null,
      "step_runs": 4,
      "waiting": 0,
      "tokens": { "card": 800, "prompt": 2100 }
    },
    {
      "key": "run|console|r3",
      "workflow": "openspec-release",
      "status": "waiting",
      "started": "2026-11-26T07:30:00Z",
      "ended": null,
      "stopped_by": null,
      "step_runs": 1,
      "waiting": 1,
      "tokens": { "card": 0, "prompt": 0 },
      "params": { "change": "mnemo-deliveries" }
    }
  ],
  "digest": "3b7d0c11"
}
"""


runJson : String
runJson =
    """
{
  "run": {
    "key": "run|console|r1",
    "workflow": "dev-plan",
    "status": "running",
    "started": "2026-11-26T09:00:00Z",
    "ended": null,
    "stopped_by": null,
    "step_runs": 3,
    "waiting": 1,
    "tokens": { "card": 1200, "prompt": 3400 }
  },
  "steps": [
    {
      "id": "plan",
      "status": "passed",
      "reason": null,
      "step_runs": [
        {
          "key": "run|console|r1/plan/1",
          "item": null,
          "attempt": 1,
          "status": "passed",
          "reason": null,
          "started": "2026-11-26T09:00:01Z",
          "ended": "2026-11-26T09:04:12Z"
        }
      ]
    },
    {
      "id": "code",
      "status": "running",
      "reason": null,
      "step_runs": [
        {
          "key": "run|console|r1/code/1",
          "item": 0,
          "attempt": 2,
          "status": "running",
          "reason": null,
          "started": "2026-11-26T09:04:20Z",
          "ended": null
        }
      ]
    },
    {
      "id": "gate",
      "status": "waiting",
      "reason": null,
      "step_runs": []
    }
  ],
  "digest": "b14e6a02"
}
"""


runNoTokensJson : String
runNoTokensJson =
    """
{
  "run": {
    "key": "run|console|r1",
    "workflow": "dev-plan",
    "status": "running",
    "started": "2026-11-26T09:00:00Z",
    "ended": null,
    "stopped_by": null,
    "step_runs": 3,
    "waiting": 1
  },
  "steps": [
    {
      "id": "plan",
      "status": "passed",
      "reason": null,
      "step_runs": [
        {
          "key": "run|console|r1/plan/1",
          "item": null,
          "attempt": 1,
          "status": "passed",
          "reason": null,
          "started": "2026-11-26T09:00:01Z",
          "ended": "2026-11-26T09:04:12Z"
        }
      ]
    },
    {
      "id": "code",
      "status": "running",
      "reason": null,
      "step_runs": [
        {
          "key": "run|console|r1/code/1",
          "item": 0,
          "attempt": 2,
          "status": "running",
          "reason": null,
          "started": "2026-11-26T09:04:20Z",
          "ended": null
        }
      ]
    },
    {
      "id": "gate",
      "status": "waiting",
      "reason": null,
      "step_runs": []
    }
  ],
  "digest": "b14e6a02"
}
"""


runsNoTokensJson : String
runsNoTokensJson =
    """
{
  "runs": [
    {
      "key": "run|console|c1",
      "workflow": "dev-plan",
      "status": "running",
      "started": "2026-11-26T14:00:00Z",
      "ended": null,
      "stopped_by": null,
      "step_runs": 3,
      "waiting": 1
    },
    {
      "key": "run|console|c2",
      "workflow": "dev-plan",
      "status": "passed",
      "started": "2026-11-26T13:00:00Z",
      "ended": "2026-11-26T13:24:00Z",
      "stopped_by": null,
      "step_runs": 4,
      "waiting": 0
    }
  ],
  "digest": "9f2c1a7e"
}
"""


runsMalformedJson : String
runsMalformedJson =
    """
{
  "runs": [
    {
      "key": "run|console|m1",
      "workflow": "dev-plan",
      "status": "running",
      "started": "2026-11-26T14:00:00Z",
      "ended": null,
      "stopped_by": null,
      "step_runs": 3,
      "waiting": 1,
      "tokens": { "card": 1200, "prompt": 3400 }
    },
    {
      "key": "run|console|m2",
      "workflow": "dev-plan",
      "started": "2026-11-26T12:00:00Z",
      "ended": "2026-11-26T12:24:00Z",
      "stopped_by": null,
      "step_runs": 4,
      "waiting": 0,
      "tokens": { "card": 800, "prompt": 2100 }
    },
    {
      "key": "run|console|m3",
      "workflow": "release",
      "status": "waiting",
      "started": "2026-11-26T11:30:00Z",
      "ended": null,
      "stopped_by": null,
      "step_runs": 1,
      "waiting": 1,
      "tokens": { "card": 0, "prompt": 0 }
    }
  ],
  "digest": "3b7d0c11"
}
"""


sessionMnemoJson : String
sessionMnemoJson =
    """
{
  "space": "console",
  "spaces": ["console", "graphos-studio"],
  "csrf": "<csrf>",
  "poll_interval": 2,
  "digest": "<digest>"
}
"""


graphJson : String
graphJson =
    """
{
  "run": "run|console|r1",
  "workflow": "dev-plan",
  "nodes": [
    { "id": "plan", "executor": "llm", "layer": 0, "foreach": false },
    { "id": "code", "executor": "delegate", "layer": 1, "foreach": true },
    { "id": "docs", "executor": "command", "layer": 1, "foreach": false },
    { "id": "gate", "executor": "human", "layer": 2, "foreach": false }
  ],
  "edges": [
    { "from": "plan", "to": "code", "implied": false },
    { "from": "plan", "to": "docs", "implied": false },
    { "from": "code", "to": "gate", "implied": false },
    { "from": "docs", "to": "gate", "implied": false },
    { "from": "plan", "to": "gate", "implied": true }
  ],
  "digest": "5c2a9d10"
}
"""


stepRunJson : String
stepRunJson =
    """
{
  "key": "run|console|r1/code/1",
  "item": 0,
  "attempt": 2,
  "status": "running",
  "reason": null,
  "started": "2026-11-26T09:04:20Z",
  "ended": null,
  "card_tokens": 1200,
  "prompt_tokens": 3400,
  "card": [
    {
      "key": "note|console|context",
      "tier": 1,
      "score": 0.92,
      "reason": null
    }
  ],
  "digest": "d7e0b3f4"
}
"""


{-| Recorded on 2026-11-26 by `mnemo orchestrate status --json` (built from
`main` of `poc-graphos`, commit 45c789b) on a space an `mnemo orchestrate`
loop held, then on the same space once the loop was interrupted, then on a
space nothing ever held. The three files are `tests/Mnemo/fixtures/orchestrator/`.
-}
orchestratorLiveJson : String
orchestratorLiveJson =
    """
{"causes":["decided","granted"],"held":0,"last_heartbeat":"2026-11-26T22:25:08Z","launched":0,"left_to_person":0,"live":true,"runs":[],"sequence":1}
"""


orchestratorGoneJson : String
orchestratorGoneJson =
    """
{"causes":["decided","granted"],"held":0,"last_heartbeat":"2026-11-26T22:25:08Z","launched":0,"left_to_person":0,"live":false,"runs":[],"sequence":1}
"""


orchestratorNeverJson : String
orchestratorNeverJson =
    """
{"causes":[],"held":null,"last_heartbeat":null,"launched":null,"left_to_person":null,"live":false,"runs":[],"sequence":null}
"""


{-| The seven words and one the command does not know (`queued`), derived from
the recorded output of the `graphos-studio` space of 2026-11-26. The words
`moves`, `later` and `remediation` could not be produced on a recorded space;
`verification.md` lists them and says how this file was derived.
-}
orchestratorWordsJson : String
orchestratorWordsJson =
    """
{
  "live": true,
  "last_heartbeat": "2026-11-26T22:25:08Z",
  "sequence": 42,
  "held": 1,
  "launched": 1,
  "left_to_person": 4,
  "causes": ["decided", "granted"],
  "runs": [
    {
      "run": "held-run",
      "status": "running",
      "word": "held",
      "reason": "a process works on it",
      "log_file": null
    },
    {
      "run": "moves-run",
      "status": "waiting",
      "word": "moves",
      "reason": "the cause decided",
      "log_file": null
    },
    {
      "run": "later-run",
      "status": "waiting",
      "word": "later",
      "reason": "the back-off of unreachable has not passed: due at 2026-11-26T22:35:08Z",
      "log_file": null
    },
    {
      "run": "waits-run",
      "status": "waiting",
      "word": "waits",
      "reason": "step approve-s3 waits for an approval",
      "log_file": null
    },
    {
      "run": "failed-run",
      "status": "failed",
      "word": "failed",
      "reason": "step code failed: exit_code: 127",
      "log_file": null
    },
    {
      "run": "remediation-run",
      "status": "waiting",
      "word": "remediation",
      "reason": "the launches of this run did not take",
      "log_file": "/home/console/.local/state/mnemo/orchestrator/console/remediation-run.log"
    },
    {
      "run": "off-run",
      "status": "stopped",
      "word": "off",
      "reason": "the run is not moved: no cause applies",
      "log_file": null
    },
    {
      "run": "queued-run",
      "status": "waiting",
      "word": "queued",
      "reason": "a queue added in a later slice holds it",
      "log_file": null
    }
  ]
}
"""


{-| The copied fixtures of `console-start-run` (`poc-graphos`): the startable
workflows of the space, the `202` answer of `POST /api/runs` and one file per
refusal. They are copied byte for byte from
`mnemo/test/fixtures/console-api/`; until that change is merged they are
marked provisional by `.scripts/mnemo-fixture-check.sh`.
-}
workflowsJson : String
workflowsJson =
    """{"digest":"bcf483a6f04f10abc9ead3dc89bd0f58","workflows":[{"available":true,"description":"Plan a change","params":["change","topic"],"reason":null,"workflow":"w-startable"},{"available":false,"description":null,"params":null,"reason":"the workflow is not imported in the space poc","workflow":"w-missing"}]}
"""


startJson : String
startJson =
    """{"digest":"a7f86149fad1f12ecc0303cd81246fa5","launch":{"log":"/log/r1.log","pid":4242},"run":{"ended":null,"key":"run|poc|r1","pause":null,"process":{"held":false},"started":"2026-11-22T00:00:00Z","status":"stopped","step_runs":0,"stopped_by":"queued","tokens":{"card":0,"prompt":0},"waiting":0,"workflow":"mnemo-plan"},"steps":[{"id":"a","reason":null,"status":"pending","step_runs":[]}]}
"""


startBusyJson : String
startBusyJson =
    """{"error":"the start of mnemo-plan is busy: another process is starting it, try again"}
"""


startLaunchFailedJson : String
startLaunchFailedJson =
    """{"error":"cannot launch the run: no such program","run":{"ended":null,"key":"run|poc|r1","pause":null,"process":{"held":false},"started":"2026-11-22T00:00:00Z","status":"stopped","step_runs":0,"stopped_by":"queued","tokens":{"card":0,"prompt":0},"waiting":0,"workflow":"mnemo-plan"}}
"""


startLiveRunJson : String
startLiveRunJson =
    """{"error":"a run with the same parameters is not final: run|poc|r1 (cancel it or wait for it)"}
"""


startMalformedJson : String
startMalformedJson =
    """{"error":"the body must be a JSON object with workflow (text), params (an object of text values) and by (text), and optionally queue (true or false)"}
"""


startNoCsrfJson : String
startNoCsrfJson =
    """{"error":"forbidden: a CSRF token bound to the session is required"}
"""


startNotImportedJson : String
startNotImportedJson =
    """{"error":"no workflow openspec-release in this space; import it with `mnemo workflow import`"}
"""


startNotStartableJson : String
startNotStartableJson =
    """{"error":"the workflow other-flow is not startable in the space poc (see console.startable)"}
"""


startParameterMissingJson : String
startParameterMissingJson =
    """{"error":"the workflow mnemo-plan needs the parameter topic (--param topic=...)"}
"""


{-| The waiting questions and approvals of the space (`GET /api/inbox`), the
fixture the console already serves on `poc-graphos` origin/main. The thread
keeps the items of the run it follows.
-}
inboxJson : String
inboxJson =
    """{"digest":"7c27a3525f39387dbebd478af0864fa2","history":[{"attempt":1,"author":"ana","kind":"approval","run":"run|poc|passed-1","step":"b","step_run":"steprun|poc|passed-1/b/-/1","time":"2026-11-22T01:00:00Z"}],"inbox":[{"attempt":1,"item":null,"kind":"question","prompt":"Which files hold the rules?","run":"run|poc|waiting-1","schema":{"additionalProperties":true,"properties":{"files":{"items":{"type":"string"},"type":"array"}},"required":["files"],"type":"object"},"since":"2026-11-22T00:00:00Z","step":"ask","step_run":"steprun|poc|waiting-1/ask/-/1"},{"attempt":1,"item":null,"kind":"approval","prompt":"Sign the report.","run":"run|poc|waiting-1","schema":null,"since":"2026-11-22T00:00:00Z","step":"gate","step_run":"steprun|poc|waiting-1/gate/-/1"}]}
"""


{-| A provisional step run whose output names the proposal file and carries
its text. `console-start-run` does not serve a step-run output yet, so this
file is written here and marked provisional.
-}
stepRunProposalJson : String
stepRunProposalJson =
    """{
  "key": "run|poc|r1/proposal/-/1",
  "run": "run|poc|r1",
  "step": "proposal",
  "item": null,
  "attempt": 1,
  "status": "passed",
  "reason": null,
  "started": "2026-11-22T00:00:00Z",
  "ended": "2026-11-22T00:01:00Z",
  "card_tokens": 0,
  "prompt_tokens": 0,
  "output": "openspec/changes/fixture-change/proposal.md: A person at an approval gate cannot see what a run proposes.",
  "digest": "provisional-step-run-proposal"
}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-orchestrators/orchestrators.json`,
`tests/Mnemo/fixtures/console-orchestrators/orchestrators.json`: four spaces, three entries
(`studio` live, `graphos` never started, `homelab` waiting) and `console` with no entry; three held runs.
-}
orchestratorsJson : String
orchestratorsJson =
    """{"digest":"953d51939388ce311bdca92ac1d12c86","host":"desk","orchestrators":[{"config":null,"directory":null,"heartbeat":null,"holder":null,"interval_seconds":null,"last_exit":null,"last_start":null,"live":false,"log":null,"name":null,"next_start":null,"program":null,"restarts":null,"space":"console","state":null,"stopped_by":null,"supervised":false,"wrapper":null},{"config":null,"directory":"/srv/studio","heartbeat":{"at":"2026-11-30T10:07:00Z","causes":["decided"],"held":1,"launched":2,"left_to_person":0,"sequence":7},"holder":{"controls":["stop"],"host":"desk","pid":4242,"since":"2026-11-30T09:30:00Z"},"interval_seconds":null,"last_exit":null,"last_start":null,"live":true,"log":"/state/console/orchestrators/studio.log","name":"studio","next_start":null,"program":null,"restarts":0,"space":"graphos-studio","state":"live","stopped_by":null,"supervised":true,"wrapper":["devenv","shell","--"]},{"config":"console-pinned.yaml","directory":"/srv/graphos","heartbeat":{"at":"2026-11-30T10:03:00Z","causes":["decided"],"held":1,"launched":2,"left_to_person":0,"sequence":3},"holder":null,"interval_seconds":30,"last_exit":null,"last_start":null,"live":false,"log":"/state/console/orchestrators/graphos.log","name":"graphos","next_start":null,"program":"mnemo-pinned","restarts":0,"space":"graphos","state":"never_started","stopped_by":null,"supervised":true,"wrapper":[]},{"config":null,"directory":"/srv/homelab","heartbeat":{"at":"2026-11-30T10:02:00Z","causes":["decided"],"held":1,"launched":2,"left_to_person":0,"sequence":2},"holder":null,"interval_seconds":null,"last_exit":{"at":"2026-11-30T09:59:00Z","code":2},"last_start":"2026-11-30T09:58:00Z","live":false,"log":"/state/console/orchestrators/homelab.log","name":"homelab","next_start":"2026-11-30T10:01:00Z","program":null,"restarts":2,"space":"homelab","state":"waiting","stopped_by":null,"supervised":true,"wrapper":[]}],"processes":[{"held":true,"host":"desk","pid":11,"run":"c0","since":"2026-11-30T09:30:00Z","space":"console","status":"running","what":"start","workflow":"dev-x"},{"held":true,"host":"desk","pid":10,"run":"c1","since":"2026-11-30T10:00:00Z","space":"console","status":"running","what":"start","workflow":"dev-x"},{"held":true,"host":"desk","pid":20,"run":"h1","since":"2026-11-30T09:00:00Z","space":"homelab","status":"waiting","what":"start","workflow":"dev-x"}],"supervisor":{"live":true}}"""


{-| The answer of a running console (`GET /api/orchestrators`, space `graphos-studio`) with no
entry: `name` null, `supervised` false, not live, a heartbeat.
-}
orchestratorsRealJson : String
orchestratorsRealJson =
    """{"digest":"a46d21dce6efcb93011785652337ae70","host":"we-framework","orchestrators":[{"config":null,"directory":null,"heartbeat":{"at":"2026-12-01T21:42:45Z","causes":["decided","granted"],"held":0,"launched":0,"left_to_person":1,"sequence":3397},"holder":null,"interval_seconds":null,"last_exit":null,"last_start":null,"live":false,"log":null,"name":null,"next_start":null,"program":null,"restarts":null,"space":"graphos-studio","state":null,"stopped_by":null,"supervised":false,"wrapper":null}],"processes":[],"supervisor":{"live":false}}"""


{-| The three cases of the contract in one answer: a supervised live entry (`studio`), an
unsupervised live space (`name` null with a `holder`) and an unsupervised dead space.
-}
orchestratorsThreeCasesJson : String
orchestratorsThreeCasesJson =
    """{"digest":"three-cases","host":"we-framework","orchestrators":[{"config":null,"directory":"/srv/studio","heartbeat":{"at":"2026-11-30T10:07:00Z","causes":["decided"],"held":1,"launched":2,"left_to_person":0,"sequence":7},"holder":{"controls":["stop"],"host":"desk","pid":4242,"since":"2026-11-30T09:30:00Z"},"interval_seconds":null,"last_exit":null,"last_start":null,"live":true,"log":"/state/console/orchestrators/studio.log","name":"studio","next_start":null,"program":null,"restarts":0,"space":"graphos-studio","state":"live","stopped_by":null,"supervised":true,"wrapper":["devenv","shell","--"]},{"config":null,"directory":null,"heartbeat":{"at":"2026-12-01T21:42:45Z","causes":["decided","granted"],"held":0,"launched":0,"left_to_person":1,"sequence":3397},"holder":{"controls":["stop"],"host":"desk","pid":4242,"since":"2026-11-30T09:30:00Z"},"interval_seconds":null,"last_exit":null,"last_start":null,"live":true,"log":null,"name":null,"next_start":null,"program":null,"restarts":null,"space":"console","state":null,"stopped_by":null,"supervised":false,"wrapper":null},{"config":null,"directory":null,"heartbeat":{"at":"2026-12-01T21:42:45Z","causes":["decided","granted"],"held":0,"launched":0,"left_to_person":1,"sequence":3397},"holder":null,"interval_seconds":null,"last_exit":null,"last_start":null,"live":false,"log":null,"name":null,"next_start":null,"program":null,"restarts":null,"space":"graphos-studio","state":null,"stopped_by":null,"supervised":false,"wrapper":null}],"processes":[],"supervisor":{"live":false}}"""


{-| The three cases with one item that does not decode (`{"space":"broken"}`) between the
first and the second.
-}
orchestratorsOneBadItemJson : String
orchestratorsOneBadItemJson =
    """{"digest":"one-bad-item","host":"we-framework","orchestrators":[{"config":null,"directory":"/srv/studio","heartbeat":{"at":"2026-11-30T10:07:00Z","causes":["decided"],"held":1,"launched":2,"left_to_person":0,"sequence":7},"holder":{"controls":["stop"],"host":"desk","pid":4242,"since":"2026-11-30T09:30:00Z"},"interval_seconds":null,"last_exit":null,"last_start":null,"live":true,"log":"/state/console/orchestrators/studio.log","name":"studio","next_start":null,"program":null,"restarts":0,"space":"graphos-studio","state":"live","stopped_by":null,"supervised":true,"wrapper":["devenv","shell","--"]},{"space":"broken"},{"config":null,"directory":null,"heartbeat":{"at":"2026-12-01T21:42:45Z","causes":["decided","granted"],"held":0,"launched":0,"left_to_person":1,"sequence":3397},"holder":{"controls":["stop"],"host":"desk","pid":4242,"since":"2026-11-30T09:30:00Z"},"interval_seconds":null,"last_exit":null,"last_start":null,"live":true,"log":null,"name":null,"next_start":null,"program":null,"restarts":null,"space":"console","state":null,"stopped_by":null,"supervised":false,"wrapper":null},{"config":null,"directory":null,"heartbeat":{"at":"2026-12-01T21:42:45Z","causes":["decided","granted"],"held":0,"launched":0,"left_to_person":1,"sequence":3397},"holder":null,"interval_seconds":null,"last_exit":null,"last_start":null,"live":false,"log":null,"name":null,"next_start":null,"program":null,"restarts":null,"space":"graphos-studio","state":null,"stopped_by":null,"supervised":false,"wrapper":null}],"processes":[],"supervisor":{"live":false}}"""


{-| Byte copy of `console-orchestrators/start.json`: the `200` of Start, the item with its digest.
-}
writeStartJson : String
writeStartJson =
    """{"config":null,"digest":"04420c6f9c0fc19433c328e1ac07895f","directory":"/srv/homelab","heartbeat":null,"holder":null,"interval_seconds":null,"last_exit":{"at":"2026-12-14T09:59:00Z","code":2},"last_start":"2026-12-14T10:00:30Z","live":false,"log":"/state/console/orchestrators/homelab.log","name":"homelab","next_start":null,"program":null,"restarts":3,"space":"homelab","state":"starting","stopped_by":null,"supervised":true,"wrapper":[]}"""


{-| Byte copy of `console-orchestrators/stop.json`: the `200` of Stop, the item with its digest.
-}
writeStopJson : String
writeStopJson =
    """{"config":null,"digest":"8231cd201ddbb2dfba626f4fa05f07cc","directory":"/srv/studio","heartbeat":null,"holder":{"controls":["stop","beat"],"host":"desk","pid":4242,"since":"2026-12-14T09:50:00Z"},"interval_seconds":null,"last_exit":null,"last_start":null,"live":true,"log":"/state/console/orchestrators/studio.log","name":"studio","next_start":null,"program":null,"restarts":0,"space":"graphos-studio","state":"live","stopped_by":"ana","supervised":true,"wrapper":["devenv","shell","--"]}"""


{-| Byte copy of `console-orchestrators/beat-refused.json`: the `409` of Beat, the reason and the item.
-}
writeBeatRefusedJson : String
writeBeatRefusedJson =
    """{"error":"the orchestrator of graphos-studio does not answer beat (its controls: stop)","item":{"config":null,"directory":"/srv/studio","heartbeat":null,"holder":{"controls":["stop"],"host":"desk","pid":4242,"since":"2026-12-14T09:50:00Z"},"interval_seconds":null,"last_exit":null,"last_start":null,"live":true,"log":"/state/console/orchestrators/studio.log","name":"studio","next_start":null,"program":null,"restarts":0,"space":"graphos-studio","state":"live","stopped_by":"ana","supervised":true,"wrapper":["devenv","shell","--"]}}"""


proposalJson : String
proposalJson =
    """{"capabilities":{"modified":[],"new":["fixture-summary"]},"change":"fixture-change","digest":"bc8284f17ba588648dac4b7414da1faf","paths":{"proposal":"openspec/changes/fixture-change/proposal.md","tasks":"openspec/changes/fixture-change/tasks.md"},"run":"run|poc|r1","source":"changes","summary":"Adds the proposal route","tasks":{"done":2,"open":3},"what_changes":["**A summary of a change, from its files.** A pure function turns the text of `proposal.md` into\\n  `why` and `what_changes`.\\n  - A sub-bullet stays with its bullet.","**One route.** `GET /api/runs/RUN/proposal` answers the summary."],"why":"A person at an approval gate cannot see what a run proposes without opening files."}
"""


{-| Copy of the merged `poc-graphos` file `mnemo/test/fixtures/console-api/deliveries.json`
at `7b100d4`, in `tests/Mnemo/fixtures/deliveries.json`: two
deliveries, `SOL-1` at `lc` with `w3` given by `ana`, and `SOL-2` at `wt` with
`w3` pending and its blocker. The JSON escapes `\u003c`/`\u003e` of the
blocker are written as `<`/`>` here, the same string once decoded.
-}
deliveriesJson : String
deliveriesJson =
    """{"deliveries":[{"approvals":[{"gates":"wt","given":{"at":"2026-12-01T10:00:02Z","by":"ana"},"id":"w3","label":"W.3. Approbation"}],"blockers":[],"current":"lc","done":2,"linear":null,"model":null,"prs":[],"pull_requests":[],"total":4,"workflow":"SOL-1"},{"approvals":[{"gates":"wt","given":null,"id":"w3","label":"W.3. Approbation"}],"blockers":["W.3. Approbation is not given: from step wt on, a person approves first with `mnemo delivery approve SOL-2 w3 --by <name>`"],"current":"wt","done":1,"linear":null,"model":null,"prs":["acme/repo#7 OPEN"],"pull_requests":[{"merged":false,"number":7,"repo":"acme/repo","state":"OPEN","title":"Worktree of the delivery","url":"https://github.com/acme/repo/pull/7"}],"total":4,"workflow":"SOL-2"}],"digest":"0be9a3eb200d8d9fe873e2b46ce237c4"}"""


{-| Copy of the merged `poc-graphos` file `mnemo/test/fixtures/console-api/delivery.json`
at `7b100d4`, in `tests/Mnemo/fixtures/delivery.json`: the board of `SOL-1`,
current step `lc`, a `g_x` gate, `w3` given by `ana` and three events.
-}
deliveryJson : String
deliveryJson =
    """{"approvals":[{"gates":"wt","given":{"at":"2026-12-01T10:00:02Z","by":"ana"},"id":"w3","label":"W.3. Approbation","reached":true}],"blockers":[],"changes":[],"current":"lc","digest":"e95e00375f0b8dff1e08b688c79dc080","done":2,"events":[{"at":"2026-12-01T10:00:03Z","by":"walker","evidence":[],"kind":"record","pr":null,"step":"wt","summary":"recorded wt"},{"at":"2026-12-01T10:00:02Z","by":"ana","evidence":["W.3. Approbation"],"kind":"approve","pr":null,"step":"wt","summary":"w3"},{"at":"2026-12-01T10:00:01Z","by":"walker","evidence":[],"kind":"record","pr":null,"step":"s0","summary":"recorded s0"}],"pull_requests":[],"steps":[{"current":false,"gate":false,"id":"s0","state":"done","title":"0. Triage"},{"current":false,"gate":false,"id":"wt","state":"done","title":"1. Worktree"},{"current":true,"gate":false,"id":"lc","state":"current","title":"2. Linear comment"},{"current":false,"gate":false,"id":"s6","state":"todo","title":"3. Code and tests"},{"current":false,"gate":true,"id":"g_x","state":"confirm","title":"Check"}],"total":4,"workflow":"SOL-1"}"""


{-| Copy of the merged `poc-graphos` file
`mnemo/test/fixtures/console-api/delivery-approve.json` at `7b100d4`, in
`tests/Mnemo/fixtures/delivery-approve.json`: the board a `200` answers, `SOL-2`
at `wt` with `w3` given by `ana` at 10:12.
-}
deliveryApproveJson : String
deliveryApproveJson =
    """{"approvals":[{"gates":"wt","given":{"at":"2026-12-01T10:12:00Z","by":"ana"},"id":"w3","label":"W.3. Approbation","reached":true}],"blockers":[],"changes":[],"current":"wt","digest":"ec3b86d263aa17f3619b7af3061dd378","done":1,"events":[{"at":"2026-12-01T10:12:00Z","by":"ana","evidence":["W.3. Approbation"],"kind":"approve","pr":null,"step":"wt","summary":"w3"},{"at":"2026-12-01T10:00:04Z","by":"walker","evidence":[],"kind":"record","pr":null,"step":"s0","summary":"recorded s0"}],"pull_requests":[{"merged":false,"number":7,"repo":"acme/repo","state":"OPEN","title":"Worktree of the delivery","url":"https://github.com/acme/repo/pull/7"}],"steps":[{"current":false,"gate":false,"id":"s0","state":"done","title":"0. Triage"},{"current":true,"gate":false,"id":"wt","state":"current","title":"1. Worktree"},{"current":false,"gate":false,"id":"lc","state":"todo","title":"2. Linear comment"},{"current":false,"gate":false,"id":"s6","state":"todo","title":"3. Code and tests"},{"current":false,"gate":true,"id":"g_x","state":"confirm","title":"Check"}],"total":4,"workflow":"SOL-2"}"""


{-| Copy of the merged `poc-graphos` file
`mnemo/test/fixtures/console-api/delivery-approve-given.json` at `7b100d4`, in
`tests/Mnemo/fixtures/delivery-approve-given.json`: the `409` of an approval
`ana` gave first.
-}
deliveryApproveGivenJson : String
deliveryApproveGivenJson =
    """{"at":"2026-12-01T10:00:02Z","by":"ana","error":"the approval w3 is already given by ana at 2026-12-01T10:00:02Z; nothing was written"}
"""


{-| Copy of the merged `poc-graphos` file
`mnemo/test/fixtures/console-api/delivery-approve-unknown.json` at `7b100d4`, in
`tests/Mnemo/fixtures/delivery-approve-unknown.json`: the `404` of an approval
the catalogue does not declare, naming the declared approvals.
-}
deliveryApproveUnknownJson : String
deliveryApproveUnknownJson =
    """{"approvals":["w3"],"error":"the approval lc is not declared in the catalogue (declared: w3)"}
"""


{-| `mnemo-step-run-actions`: the `200` answer of `POST /api/runs/<run>/rerun`,
copied byte for byte from `poc-graphos` `mnemo/test/fixtures/console-api/control-rerun.json`
(merged): the run stopped by `rerun` and its `launch`.
-}
controlRerunJson : String
controlRerunJson =
    """{"digest":"5b3c407d420068dfbd989ac537acdef4","launch":{"log":"/state/mnemo/orchestrator/poc/w-ctl.log","pid":4242},"run":{"ended":null,"key":"run|poc|w-ctl","pause":null,"process":{"held":false},"started":"2026-11-22T00:00:00Z","status":"stopped","step_runs":4,"stopped_by":"rerun","tokens":{"card":0,"prompt":0},"waiting":0,"workflow":"w-ctl"},"steps":[{"id":"a","reason":null,"status":"passed","step_runs":[{"attempt":1,"ended":"2026-11-22T00:01:00Z","item":null,"key":"steprun|poc|w-ctl/a/-/1","reason":null,"started":"2026-11-22T00:01:00Z","status":"passed"}]},{"id":"b","reason":null,"status":"pending","step_runs":[{"attempt":1,"ended":"2026-11-22T00:02:00Z","item":null,"key":"steprun|poc|w-ctl/b/-/1","reason":null,"started":"2026-11-22T00:02:00Z","status":"passed"}]},{"id":"c","reason":null,"status":"pending","step_runs":[{"attempt":1,"ended":"2026-11-22T00:03:00Z","item":null,"key":"steprun|poc|w-ctl/c/-/1","reason":null,"started":"2026-11-22T00:03:00Z","status":"passed"}]},{"id":"d","reason":null,"status":"passed","step_runs":[{"attempt":1,"ended":"2026-11-22T00:04:00Z","item":null,"key":"steprun|poc|w-ctl/d/-/1","reason":null,"started":"2026-11-22T00:04:00Z","status":"passed"}]}]}
"""


{-| `console-retry-note`: the `200` answer of `POST /api/runs/<run>/retry`,
copied byte for byte from `poc-graphos` `mnemo/test/fixtures/console-api/control-retry.json`
(merged as poc-graphos #121): the run object, which may still read `failed`, and its `launch`.
-}
controlRetryJson : String
controlRetryJson =
    """{"digest":"444a3990e7c121251af859a8734b60ba","launch":{"log":"/state/mnemo/orchestrator/poc/w-ctl.log","pid":4242},"run":{"ended":"2026-11-22T00:00:00Z","key":"run|poc|w-ctl","pause":null,"started":"2026-11-22T00:00:00Z","status":"failed","step_runs":2,"stopped_by":null,"tokens":{"card":0,"prompt":0},"waiting":0,"workflow":"w-ctl"},"steps":[{"id":"a","reason":null,"status":"passed","step_runs":[{"attempt":1,"ended":"2026-11-22T00:01:00Z","item":null,"key":"steprun|poc|w-ctl/a/-/1","reason":null,"started":"2026-11-22T00:01:00Z","status":"passed"}]},{"id":"b","reason":null,"status":"pending","step_runs":[{"attempt":1,"ended":"2026-11-22T00:10:00Z","item":null,"key":"steprun|poc|w-ctl/b/-/1","reason":null,"started":"2026-11-22T00:10:00Z","status":"failed"}]},{"id":"c","reason":null,"status":"pending","step_runs":[]},{"id":"d","reason":null,"status":"pending","step_runs":[]}]}
"""


{-| `console-retry-note`: the `409` answer of the same route, copied byte for byte
from `control-retry-refused.json`.
-}
controlRetryRefusedJson : String
controlRetryRefusedJson =
    """{"error":"the step a of the run w-ctl is passed: only a step whose last attempt failed takes a grant"}
"""


{-| `mnemo-step-run-actions`: `GET /api/step-runs/<step-run>` with `page` and
`trace`, copied byte for byte from `poc-graphos` `mnemo/test/fixtures/console-api/step-run.json`
as `console-step-run-links` emits it (merged as poc-graphos #69, `7b100d4`).
A `\\n` here is the JSON escape of the file, doubled for Elm.
-}
stepRunLinksJson : String
stepRunLinksJson =
    """{"answered":null,"approval":null,"attempt":1,"card":[{"how":"the first candidate","key":"step|poc|w-passed/a","rank":1,"reason":"the first candidate","score":1,"tier":1,"tokens":10,"type":"shown","via":[]},{"how":"step → fact","key":"fact|poc|left","reason":"no space","score":0.4,"tier":null,"tokens":12,"type":"left_out","via":["step|poc|w-passed/a","fact|poc|left"]}],"card_tokens":10,"digest":"2a9562175415ebdad52450e05ed33859","ended":"2026-11-22T01:00:00Z","grants":[],"item":null,"key":"steprun|poc|passed-1/a/-/1","log":{"bytes":71,"stderr":"warning: one file was skipped\\n","stdout":"built 3 files\\n","truncated":{"stderr":false,"stdout":false}},"output":null,"page":"/step-runs/steprun%7Cpoc%7Cpassed-1%2Fa%2F-%2F1","prompt_tokens":null,"reason":null,"run":"run|poc|passed-1","started":"2026-11-22T00:00:00Z","status":"passed","step":"a","trace":null}
"""


{-| Copy of the merged `poc-graphos` file
`mnemo/test/fixtures/console-api/delivery-pending.json` at `7b100d4`
(`console-delivery-links-spaces`, #70), in `tests/Mnemo/fixtures/delivery-pending.json`:
the board of `SOL-2` waiting for `w3`, with `done`, `total`, `pull_requests`,
`changes` and each event's `evidence` and `pr`.
-}
deliveryPendingJson : String
deliveryPendingJson =
    """{"approvals":[{"gates":"wt","given":null,"id":"w3","label":"W.3. Approbation","reached":true}],"blockers":["W.3. Approbation is not given: from step wt on, a person approves first with `mnemo delivery approve SOL-2 w3 --by <name>`"],"changes":[],"current":"wt","digest":"0099995c488a51ff7e1a1566ffcae238","done":1,"events":[{"at":"2026-12-01T10:00:04Z","by":"walker","evidence":[],"kind":"record","pr":null,"step":"s0","summary":"recorded s0"}],"pull_requests":[{"merged":false,"number":7,"repo":"acme/repo","state":"OPEN","title":"Worktree of the delivery","url":"https://github.com/acme/repo/pull/7"}],"steps":[{"current":false,"gate":false,"id":"s0","state":"done","title":"0. Triage"},{"current":true,"gate":false,"id":"wt","state":"current","title":"1. Worktree"},{"current":false,"gate":false,"id":"lc","state":"todo","title":"2. Linear comment"},{"current":false,"gate":false,"id":"s6","state":"todo","title":"3. Code and tests"},{"current":false,"gate":true,"id":"g_x","state":"confirm","title":"Check"}],"total":4,"workflow":"SOL-2"}"""


{-| Copy of the merged `poc-graphos` file
`mnemo/test/fixtures/console-api/spaces.json` at `7b100d4`, in
`tests/Mnemo/fixtures/spaces.json`: `GET /api/spaces` with the served `console`
(selected) and `graphos-studio`, and `homelab`, not served.
-}
spacesJson : String
spacesJson =
    """{"digest":"bdcf96759c40e24dda5d5a7461e9ae92","error":null,"spaces":[{"counts":{"deliveries":0,"failed":0,"last_activity":"2026-12-01T09:00:00Z","nodes":2,"runs":2,"waiting":1},"hint":null,"selected":true,"served":true,"space":"console"},{"counts":{"deliveries":0,"failed":0,"last_activity":null,"nodes":0,"runs":0,"waiting":0},"hint":null,"selected":false,"served":true,"space":"graphos-studio"},{"counts":{"deliveries":0,"failed":1,"last_activity":"2026-11-29T08:00:00Z","nodes":1,"runs":1,"waiting":0},"hint":"not served by this console: add homelab to console.spaces in the configuration","selected":false,"served":false,"space":"homelab"}]}"""


{-| Copy of the poc-graphos file `mnemo/test/fixtures/console-api/step-run-transcript.json`
(`delegate-live-transcript`), in `tests/Mnemo/fixtures/step-run-transcript.json`: a
finished step run read from the start.
-}
transcriptJson : String
transcriptJson =
    """{"digest":"5ab1508ce1e401b595804720db665fda","key":"steprun|poc|passed-1/a/-/1","live":false,"next":6,"source":"delegate","status":"passed","truncated":false,"turns":[{"index":0,"kind":"step","phase":"start"},{"arguments":{"path":"README.md"},"id":"yXTvo2mogrvdIbolfRrQjazq9USKvtv9","index":1,"kind":"tool_call","name":"read"},{"error":false,"id":"yXTvo2mogrvdIbolfRrQjazq9USKvtv9","index":2,"kind":"tool_result","output":"Read file README.md, lines 1-3\\n1: # Sample Project\\n2: \\n3: A tiny readme."},{"cost":0,"index":3,"kind":"step","phase":"finish","tokens":{"cache":{"read":0,"write":0},"input":15004,"output":21,"reasoning":90}},{"index":4,"kind":"step","phase":"start"},{"index":5,"kind":"assistant","text":"The first line of `README.md` is:\\n\\n```\\n# Sample Project\\n```"}],"unavailable":null}"""


{-| Copy of `step-run-transcript-live.json`: a running step run read
`after=2`, so its first turn has index 2.
-}
transcriptLiveJson : String
transcriptLiveJson =
    """{"digest":"1f0236e3a32f762d3376674fab27d6ba","key":"steprun|poc|running-1/a/-/1","live":true,"next":4,"source":"delegate","status":"running","truncated":false,"turns":[{"error":false,"id":"yXTvo2mogrvdIbolfRrQjazq9USKvtv9","index":2,"kind":"tool_result","output":"Read file README.md, lines 1-3\\n1: # Sample Project\\n2: \\n3: A tiny readme."},{"cost":0,"index":3,"kind":"step","phase":"finish","tokens":{"cache":{"read":0,"write":0},"input":15004,"output":21,"reasoning":90}}],"unavailable":null}"""


transcriptNoneJson : String
transcriptNoneJson =
    """
{
  "key": "steprun|poc|w-ins/s4/-/1",
  "status": "passed",
  "live": false,
  "source": "none",
  "turns": [],
  "next": 0,
  "truncated": false,
  "unavailable": "this step run started before transcripts existed"
}
"""


{-| Copied byte for byte from poc-graphos `origin/main`
`2e80df9` `mnemo/test/fixtures/console-api/run-graph.json`: the graph of the
fixed space (a branch, a join, a fan-out and an implied dependency).
`.scripts/mnemo-fixture-check.sh` compares the copy.
-}
runGraphJson : String
runGraphJson =
    """
{"digest":"6205c25b15fa532684ecad187202c971","edges":[{"from":"plan","implied":false,"to":"left"},{"from":"plan","implied":false,"to":"right"},{"from":"left","implied":false,"to":"join"},{"from":"right","implied":false,"to":"join"},{"from":"join","implied":false,"to":"fan"},{"from":"plan","implied":true,"to":"after"},{"from":"join","implied":false,"to":"after"}],"nodes":[{"executor":"command","foreach":false,"id":"plan","layer":0},{"executor":"command","foreach":false,"id":"left","layer":1},{"executor":"command","foreach":false,"id":"right","layer":1},{"executor":"command","foreach":false,"id":"join","layer":2},{"executor":"command","foreach":true,"id":"fan","layer":3},{"executor":"command","foreach":false,"id":"after","layer":3}],"run":"run|poc|graph-1","workflow":"w-graph"}
"""


{-| Copied byte for byte from poc-graphos `origin/main` `2e80df9`
`mnemo/test/fixtures/console-api/step-run-trace.json` (the step-run trace route
of `step-run-trace-route`, poc-graphos #105): two model calls in the mode
`content`, the first with a tool call.
-}
stepRunTraceJson : String
stepRunTraceJson =
    """
{"calls":[{"completion_tokens":9,"finish_reason":"tool_calls","head":null,"index":1,"messages":[{"content":"You answer in one line.","role":"system"},{"content":"Which file holds the rules?","role":"user"}],"prompt_tokens":64,"reasoning":null,"response":"{\\"content\\":\\"Let me look.\\"}","seconds":0.5,"tool_calls":[{"arguments":"{\\"path\\":\\"rules.md\\"}","id":"call-1","name":"read_file","output":"ok"}],"truncated":false},{"completion_tokens":9,"finish_reason":"stop","head":null,"index":2,"messages":[{"content":"You answer in one line.","role":"system"},{"content":"Which file holds the rules?","role":"user"},{"content":"","role":"assistant","tool_calls":[{"arguments":"{\\"path\\":\\"rules.md\\"}","id":"call-1","name":"read_file"}]},{"content":"ok","role":"tool","tool_call_id":"call-1"}],"prompt_tokens":64,"reasoning":"The tool returned the file.","response":"{\\"content\\":\\"rules.md\\"}","seconds":0.5,"tool_calls":[],"truncated":false}],"digest":"acaa3cea5e04c2f5a4b05b81ba697fba","key":"steprun|poc|passed-1/b/-/1","mode":"content","tool_calls":[{"name":"read_file","outcome":"ran"}],"truncated":false,"unavailable":null}
"""


{-| Copied byte for byte from poc-graphos `origin/main` `2e80df9`
`mnemo/test/fixtures/console-api/step-run-trace-sizes.json`: a trace in the
mode `sizes`, no call and the reason.
-}
stepRunTraceSizesJson : String
stepRunTraceSizesJson =
    """
{"calls":[],"digest":"b540ea97077bb429c92ff02f16a035d2","key":"steprun|poc|failed-1/a/-/2","mode":"sizes","tool_calls":[{"name":"read_file","outcome":"ran"}],"truncated":false,"unavailable":"trace content was not recorded: the mode was sizes, so only the metadata is kept"}
"""


{-| Copied byte for byte from poc-graphos `origin/main` `2e80df9`
`mnemo/test/fixtures/console-api/control-cancel.json`: the answer of
`POST /api/runs/<run>/cancel`.
-}
controlCancelJson : String
controlCancelJson =
    """
{"digest":"88be9b4791e283aa45cbfe4b32c74aa9","run":{"ended":"2026-11-22T00:00:00Z","key":"run|poc|w-ctl","pause":null,"started":"2026-11-22T00:00:00Z","status":"cancelled","step_runs":1,"stopped_by":null,"tokens":{"card":0,"prompt":0},"waiting":1,"workflow":"w-ctl"},"steps":[{"id":"a","reason":null,"status":"waiting","step_runs":[{"attempt":1,"ended":null,"item":null,"key":"steprun|poc|w-ctl/a/-/1","reason":null,"started":"2026-11-22T00:01:00Z","status":"waiting"}]},{"id":"b","reason":null,"status":"pending","step_runs":[]},{"id":"c","reason":null,"status":"pending","step_runs":[]},{"id":"d","reason":null,"status":"pending","step_runs":[]}]}
"""


{-| Copied byte for byte from poc-graphos `origin/main` `2e80df9`
`mnemo/test/fixtures/console-api/control-resume.json`: the answer of
`POST /api/runs/<run>/resume`.
-}
controlResumeJson : String
controlResumeJson =
    """
{"digest":"5678baad0df2a0f21f0f2601945d7ec9","launch":{"log":"/state/mnemo/orchestrator/poc/w-ctl.log","pid":4242},"run":{"ended":"2026-11-22T00:00:00Z","key":"run|poc|w-ctl","pause":null,"process":{"held":false},"started":"2026-11-22T00:00:00Z","status":"stopped","step_runs":1,"stopped_by":"paused","tokens":{"card":0,"prompt":0},"waiting":0,"workflow":"w-ctl"},"steps":[{"id":"a","reason":null,"status":"passed","step_runs":[{"attempt":1,"ended":"2026-11-22T00:01:00Z","item":null,"key":"steprun|poc|w-ctl/a/-/1","reason":null,"started":"2026-11-22T00:01:00Z","status":"passed"}]},{"id":"b","reason":null,"status":"pending","step_runs":[]},{"id":"c","reason":null,"status":"pending","step_runs":[]},{"id":"d","reason":null,"status":"pending","step_runs":[]}]}
"""


{-| Copied byte for byte from poc-graphos `origin/main` `2e80df9`
`mnemo/test/fixtures/console-api/run-held.json`: a run a process holds, with its
record.
-}
runHeldJson : String
runHeldJson =
    """
{"digest":"8d9521fc86f3d1fbde765eb108c2443c","run":{"ended":null,"key":"run|poc|w-ctl","pause":{"at":"2026-11-22T00:00:00Z","by":"ana","reason":"lunch"},"process":{"held":true,"host":"desk","pid":4242,"since":"2026-11-22T01:00:00Z","what":"start"},"started":"2026-11-22T00:00:00Z","status":"running","step_runs":2,"stopped_by":null,"tokens":{"card":0,"prompt":0},"waiting":0,"workflow":"w-ctl"},"steps":[{"id":"a","reason":null,"status":"passed","step_runs":[{"attempt":1,"ended":"2026-11-22T00:01:00Z","item":null,"key":"steprun|poc|w-ctl/a/-/1","reason":null,"started":"2026-11-22T00:01:00Z","status":"passed"}]},{"id":"b","reason":null,"status":"running","step_runs":[{"attempt":1,"ended":null,"item":null,"key":"steprun|poc|w-ctl/b/-/1","reason":null,"started":"2026-11-22T00:02:00Z","status":"running"}]},{"id":"c","reason":null,"status":"pending","step_runs":[]},{"id":"d","reason":null,"status":"pending","step_runs":[]}]}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config.json` (`config-edit-in-place`, poc-graphos #122, origin/main 901a2e3): `GET /api/config`, with `hash`, `read_only`, and per leaf `path` (array), `path_text`, `type` and `enum`.
-}
consoleConfigJson : String
consoleConfigJson =
    """
{"concurrency":{"default":1,"enum":[],"path":["concurrency"],"path_text":"concurrency","source":"default","type":"integer","value":1},"console":{"host":{"default":"127.0.0.1","enum":[],"path":["console","host"],"path_text":"console.host","source":"default","type":"string","value":"127.0.0.1"},"poll_seconds":{"default":2,"enum":[],"path":["console","poll_seconds"],"path_text":"console.poll_seconds","source":"default","type":"integer","value":2},"port":{"default":7480,"enum":[],"path":["console","port"],"path_text":"console.port","source":"default","type":"integer","value":7480},"spaces":{"default":["poc"],"enum":[],"path":["console","spaces"],"path_text":"console.spaces","source":"default","type":"list","value":["poc"]},"token_entry":{"default":"MNEMO_CONSOLE_TOKEN","enum":[],"path":["console","token_entry"],"path_text":"console.token_entry","source":"default","type":"entry","value":{"entry":"MNEMO_CONSOLE_TOKEN","status":"missing"}}},"default_profile":{"default":null,"enum":[],"path":["default_profile"],"path_text":"default_profile","source":"file","type":"string","value":"ornith-1.5-9b"},"delegates":{},"delivery":{},"hash":"f9847f6254f1a2b1805f248394b17ae6","linear":{"token_entry":{"default":"LINEAR_ACCESS_TOKEN","enum":[],"path":["linear","token_entry"],"path_text":"linear.token_entry","source":"default","type":"entry","value":{"entry":"LINEAR_ACCESS_TOKEN","status":"missing"}}},"memory":{"password_entry":{"default":null,"enum":[],"path":["memory","password_entry"],"path_text":"memory.password_entry","source":"file","type":"entry","value":{"entry":"MNEMO_NEO4J_PASSWORD","status":"configured"}},"url":{"default":null,"enum":[],"path":["memory","url"],"path_text":"memory.url","source":"file","type":"string","value":"http://127.0.0.1:7477"}},"orchestrator":{"abandoned_grace_seconds":{"default":600,"enum":[],"path":["orchestrator","abandoned_grace_seconds"],"path_text":"orchestrator.abandoned_grace_seconds","source":"default","type":"integer","value":600},"backoff_base_seconds":{"default":60,"enum":[],"path":["orchestrator","backoff_base_seconds"],"path_text":"orchestrator.backoff_base_seconds","source":"default","type":"integer","value":60},"backoff_max_seconds":{"default":1800,"enum":[],"path":["orchestrator","backoff_max_seconds"],"path_text":"orchestrator.backoff_max_seconds","source":"default","type":"integer","value":1800},"interval_seconds":{"default":30,"enum":[],"path":["orchestrator","interval_seconds"],"path_text":"orchestrator.interval_seconds","source":"default","type":"integer","value":30},"max_chain_depth":{"default":3,"enum":[],"path":["orchestrator","max_chain_depth"],"path_text":"orchestrator.max_chain_depth","source":"default","type":"integer","value":3},"max_launches":{"default":3,"enum":[],"path":["orchestrator","max_launches"],"path_text":"orchestrator.max_launches","source":"default","type":"integer","value":3},"max_runs":{"default":1,"enum":[],"path":["orchestrator","max_runs"],"path_text":"orchestrator.max_runs","source":"default","type":"integer","value":1},"resume":{"default":["queued","decided","granted","unreachable"],"enum":[],"path":["orchestrator","resume"],"path_text":"orchestrator.resume","source":"default","type":"list","value":["queued","decided","granted","unreachable"]}},"plasticity":{"consolidate_above":{"default":10,"enum":[],"path":["plasticity","consolidate_above"],"path_text":"plasticity.consolidate_above","source":"default","type":"integer","value":10},"failure_rate":{"default":0.1,"enum":[],"path":["plasticity","failure_rate"],"path_text":"plasticity.failure_rate","source":"default","type":"number","value":0.1},"frozen":{"default":false,"enum":[],"path":["plasticity","frozen"],"path_text":"plasticity.frozen","source":"default","type":"boolean","value":false},"half_life_days":{"default":30,"enum":[],"path":["plasticity","half_life_days"],"path_text":"plasticity.half_life_days","source":"default","type":"number","value":30},"initial_weight":{"default":0.2,"enum":[],"path":["plasticity","initial_weight"],"path_text":"plasticity.initial_weight","source":"default","type":"number","value":0.2},"max_learned_links":{"default":50,"enum":[],"path":["plasticity","max_learned_links"],"path_text":"plasticity.max_learned_links","source":"default","type":"integer","value":50},"max_new_pairs":{"default":5,"enum":[],"path":["plasticity","max_new_pairs"],"path_text":"plasticity.max_new_pairs","source":"default","type":"integer","value":5},"observed_rate":{"default":0.2,"enum":[],"path":["plasticity","observed_rate"],"path_text":"plasticity.observed_rate","source":"default","type":"number","value":0.2},"prune_below":{"default":2.0e-2,"enum":[],"path":["plasticity","prune_below"],"path_text":"plasticity.prune_below","source":"default","type":"number","value":2.0e-2},"reported_rate":{"default":5.0e-2,"enum":[],"path":["plasticity","reported_rate"],"path_text":"plasticity.reported_rate","source":"default","type":"number","value":5.0e-2}},"profiles":{"ornith-1.5-9b.card_cap":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","card_cap"],"path_text":"profiles.ornith-1.5-9b.card_cap","source":"file","type":"integer","value":2000},"ornith-1.5-9b.default_preset":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","default_preset"],"path_text":"profiles.ornith-1.5-9b.default_preset","source":"file","type":"string","value":"plain"},"ornith-1.5-9b.keep_reasoning":{"default":false,"enum":[],"path":["profiles","ornith-1.5-9b","keep_reasoning"],"path_text":"profiles.ornith-1.5-9b.keep_reasoning","source":"default","type":"boolean","value":false},"ornith-1.5-9b.kind":{"default":"chat","enum":["chat","decision"],"path":["profiles","ornith-1.5-9b","kind"],"path_text":"profiles.ornith-1.5-9b.kind","source":"default","type":"string","value":"chat"},"ornith-1.5-9b.model":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","model"],"path_text":"profiles.ornith-1.5-9b.model","source":"file","type":"string","value":"ornith/1.5-9b"},"ornith-1.5-9b.no_fallback":{"default":false,"enum":[],"path":["profiles","ornith-1.5-9b","no_fallback"],"path_text":"profiles.ornith-1.5-9b.no_fallback","source":"default","type":"boolean","value":false},"ornith-1.5-9b.overhead":{"default":600,"enum":[],"path":["profiles","ornith-1.5-9b","overhead"],"path_text":"profiles.ornith-1.5-9b.overhead","source":"default","type":"integer","value":600},"ornith-1.5-9b.presets.plain.temperature":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","presets","plain","temperature"],"path_text":"profiles.ornith-1.5-9b.presets.plain.temperature","source":"file","type":"number","value":0.1},"ornith-1.5-9b.request_size":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","request_size"],"path_text":"profiles.ornith-1.5-9b.request_size","source":"file","type":"integer","value":8192},"ornith-1.5-9b.reserved_output":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","reserved_output"],"path_text":"profiles.ornith-1.5-9b.reserved_output","source":"file","type":"integer","value":1024},"ornith-1.5-9b.slots":{"default":1,"enum":[],"path":["profiles","ornith-1.5-9b","slots"],"path_text":"profiles.ornith-1.5-9b.slots","source":"file","type":"integer","value":2},"ornith-1.5-9b.thinking":{"default":true,"enum":[],"path":["profiles","ornith-1.5-9b","thinking"],"path_text":"profiles.ornith-1.5-9b.thinking","source":"default","type":"boolean","value":true},"ornith-1.5-9b.url":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","url"],"path_text":"profiles.ornith-1.5-9b.url","source":"file","type":"string","value":"http://127.0.0.1:8080"}},"read_only":false,"sources":{},"space":{"default":null,"enum":[],"path":["space"],"path_text":"space","source":"file","type":"string","value":"poc"},"tool_manifests":{"default":[],"enum":[],"path":["tool_manifests"],"path_text":"tool_manifests","source":"default","type":"list","value":[]},"trace":{"max_bytes_per_call":{"default":262144,"enum":[],"path":["trace","max_bytes_per_call"],"path_text":"trace.max_bytes_per_call","source":"default","type":"integer","value":262144},"max_bytes_per_step":{"default":2097152,"enum":[],"path":["trace","max_bytes_per_step"],"path_text":"trace.max_bytes_per_step","source":"default","type":"integer","value":2097152},"mode":{"default":"sizes","enum":["off","sizes","content"],"path":["trace","mode"],"path_text":"trace.mode","source":"file","type":"string","value":"sizes"},"retain_days":{"default":7,"enum":[],"path":["trace","retain_days"],"path_text":"trace.retain_days","source":"file","type":"integer","value":7}},"walk":{"about_factor":{"default":0.5,"enum":[],"path":["walk","about_factor"],"path_text":"walk.about_factor","source":"default","type":"number","value":0.5},"depth":{"default":2,"enum":[],"path":["walk","depth"],"path_text":"walk.depth","source":"default","type":"integer","value":2},"floor":{"default":5.0e-2,"enum":[],"path":["walk","floor"],"path_text":"walk.floor","source":"default","type":"number","value":5.0e-2},"import_factor":{"default":0.5,"enum":[],"path":["walk","import_factor"],"path_text":"walk.import_factor","source":"default","type":"number","value":0.5}}}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config-preview.json` (`config-edit-in-place`, poc-graphos #122, origin/main 901a2e3): a preview with `changed_paths`.
-}
configPreviewJson : String
configPreviewJson =
    """
{"changed":["profiles.ornith-1.5-9b.slots","trace.mode"],"changed_paths":[["profiles","ornith-1.5-9b","slots"],["trace","mode"]],"diff":"--- /home/user/.config/mnemo/config.yaml\\n+++ /home/user/.config/mnemo/config.yaml (proposed)\\n@@ -1,22 +1,22 @@\\n # Mnemo configuration (an excerpt of the shape of a real file).\\n space: poc                                  # the served space\\n memory: {url: \\"http://127.0.0.1:7477\\", password_entry: MNEMO_NEO4J_PASSWORD}   # an entry name, never a value\\n \\n default_profile: ornith-1.5-9b\\n profiles:\\n   # The local model, through the gateway.\\n   ornith-1.5-9b:\\n     url: \\"http://127.0.0.1:8080\\"\\n     model: ornith/1.5-9b\\n     request_size: 8192                        # tokens per request\\n     reserved_output: 1024\\n     card_cap: 2000\\n-    slots: 2                  # parallel calls\\n+    slots: 3                  # parallel calls\\n     # recall_tool: true                       # off by default\\n     default_preset: plain\\n     presets:\\n       plain: {temperature: 0.1}\\n \\n trace:\\n-  mode: sizes                                 # off, sizes or content\\n+  mode: content                                 # off, sizes or content\\n   retain_days: 7\\n","errors":[],"restart":["console","orchestrators"],"warnings":[],"yaml":"# Mnemo configuration (an excerpt of the shape of a real file).\\nspace: poc                                  # the served space\\nmemory: {url: \\"http://127.0.0.1:7477\\", password_entry: MNEMO_NEO4J_PASSWORD}   # an entry name, never a value\\n\\ndefault_profile: ornith-1.5-9b\\nprofiles:\\n  # The local model, through the gateway.\\n  ornith-1.5-9b:\\n    url: \\"http://127.0.0.1:8080\\"\\n    model: ornith/1.5-9b\\n    request_size: 8192                        # tokens per request\\n    reserved_output: 1024\\n    card_cap: 2000\\n    slots: 3                  # parallel calls\\n    # recall_tool: true                       # off by default\\n    default_preset: plain\\n    presets:\\n      plain: {temperature: 0.1}\\n\\ntrace:\\n  mode: content                                 # off, sizes or content\\n  retain_days: 7\\n"}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config-apply.json` (`config-edit-in-place`, poc-graphos #122, origin/main 901a2e3): an apply.
-}
configApplyJson : String
configApplyJson =
    """
{"changed":["profiles.ornith-1.5-9b.slots","trace.mode"],"changed_paths":[["profiles","ornith-1.5-9b","slots"],["trace","mode"]],"diff":"--- /home/user/.config/mnemo/config.yaml\\n+++ /home/user/.config/mnemo/config.yaml (proposed)\\n@@ -1,22 +1,22 @@\\n # Mnemo configuration (an excerpt of the shape of a real file).\\n space: poc                                  # the served space\\n memory: {url: \\"http://127.0.0.1:7477\\", password_entry: MNEMO_NEO4J_PASSWORD}   # an entry name, never a value\\n \\n default_profile: ornith-1.5-9b\\n profiles:\\n   # The local model, through the gateway.\\n   ornith-1.5-9b:\\n     url: \\"http://127.0.0.1:8080\\"\\n     model: ornith/1.5-9b\\n     request_size: 8192                        # tokens per request\\n     reserved_output: 1024\\n     card_cap: 2000\\n-    slots: 2                  # parallel calls\\n+    slots: 3                  # parallel calls\\n     # recall_tool: true                       # off by default\\n     default_preset: plain\\n     presets:\\n       plain: {temperature: 0.1}\\n \\n trace:\\n-  mode: sizes                                 # off, sizes or content\\n+  mode: content                                 # off, sizes or content\\n   retain_days: 7\\n","errors":[],"restart":["console","orchestrators"],"warnings":[],"yaml":"# Mnemo configuration (an excerpt of the shape of a real file).\\nspace: poc                                  # the served space\\nmemory: {url: \\"http://127.0.0.1:7477\\", password_entry: MNEMO_NEO4J_PASSWORD}   # an entry name, never a value\\n\\ndefault_profile: ornith-1.5-9b\\nprofiles:\\n  # The local model, through the gateway.\\n  ornith-1.5-9b:\\n    url: \\"http://127.0.0.1:8080\\"\\n    model: ornith/1.5-9b\\n    request_size: 8192                        # tokens per request\\n    reserved_output: 1024\\n    card_cap: 2000\\n    slots: 3                  # parallel calls\\n    # recall_tool: true                       # off by default\\n    default_preset: plain\\n    presets:\\n      plain: {temperature: 0.1}\\n\\ntrace:\\n  mode: content                                 # off, sizes or content\\n  retain_days: 7\\n"}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config-conflict.json` (`config-edit-in-place`, poc-graphos #122, origin/main 901a2e3): the `409` of a stale `hash`.
-}
configConflictJson : String
configConflictJson =
    """
{"error":"the configuration changed since it was read (its hash is now f9847f6254f1a2b1805f248394b17ae6)","hash":"f9847f6254f1a2b1805f248394b17ae6"}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config-invalid.json` (`config-edit-in-place`, poc-graphos #122, origin/main 901a2e3): the `422` of an invalid document.
-}
configInvalidJson : String
configInvalidJson =
    """
{"error":"trace: retain_days must be at least 1","errors":["trace: retain_days must be at least 1"]}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config-refused.json` (`config-edit-in-place`, poc-graphos #122, origin/main 901a2e3): the `422` with `in_place: false`.
-}
configRefusedJson : String
configRefusedJson =
    """
{"error":"cannot edit memory.password_entry in place: it is inside a flow mapping, which a removal would have to cut apart","errors":["cannot edit memory.password_entry in place: it is inside a flow mapping, which a removal would have to cut apart"],"in_place":false}
"""


{-| Derived (not a poc-graphos file): the contract's shape (`path` arrays, `type`, `enum`, `hash`, `read_only`) over a configuration with two profiles named with a dot, a delegate and a source, so the records can be tested.
-}
configRecordsJson : String
configRecordsJson =
    """
{"concurrency":{"default":1,"enum":[],"path":["concurrency"],"path_text":"concurrency","source":"file","type":"integer","value":1},"console":{"host":{"default":"127.0.0.1","enum":[],"path":["console","host"],"path_text":"console.host","source":"file","type":"string","value":"127.0.0.1"},"poll_seconds":{"default":2,"enum":[],"path":["console","poll_seconds"],"path_text":"console.poll_seconds","source":"file","type":"integer","value":2},"port":{"default":7480,"enum":[],"path":["console","port"],"path_text":"console.port","source":"file","type":"integer","value":7482},"spaces":{"default":["graphos-studio"],"enum":[],"path":["console","spaces"],"path_text":"console.spaces","source":"default","type":"list","value":["graphos-studio"]},"token_entry":{"default":"MNEMO_CONSOLE_TOKEN","enum":[],"path":["console","token_entry"],"path_text":"console.token_entry","source":"file","type":"entry","value":{"entry":"MNEMO_CONSOLE_TOKEN","status":"configured"}}},"default_profile":{"default":null,"enum":[],"path":["default_profile"],"path_text":"default_profile","source":"file","type":"string","value":"ornith-1.5-9b"},"delegates":{"studio-agent.answer_from":{"default":null,"enum":[],"path":["delegates","studio-agent","answer_from"],"path_text":"delegates.studio-agent.answer_from","source":"file","type":"string","value":"assistant_text"},"studio-agent.argv":{"default":null,"enum":[],"path":["delegates","studio-agent","argv"],"path_text":"delegates.studio-agent.argv","source":"file","type":"list","value":["opencode","run","--auto","--format","json","--model","litellm/ollama-cloud/deepseek-v4.1-flash"]},"studio-agent.slots":{"default":1,"enum":[],"path":["delegates","studio-agent","slots"],"path_text":"delegates.studio-agent.slots","source":"file","type":"integer","value":4},"studio-agent.slots_dir":{"default":null,"enum":[],"path":["delegates","studio-agent","slots_dir"],"path_text":"delegates.studio-agent.slots_dir","source":"file","type":"string","value":"/tmp/opencode-run-slots"},"studio-agent.timeout_seconds":{"default":1800,"enum":[],"path":["delegates","studio-agent","timeout_seconds"],"path_text":"delegates.studio-agent.timeout_seconds","source":"file","type":"integer","value":7200}},"delivery":{},"hash":"0f0e0d0c0b0a09080706050403020100","linear":{"token_entry":{"default":"LINEAR_ACCESS_TOKEN","enum":[],"path":["linear","token_entry"],"path_text":"linear.token_entry","source":"default","type":"entry","value":{"entry":"LINEAR_ACCESS_TOKEN","status":"missing"}}},"memory":{"password_entry":{"default":null,"enum":[],"path":["memory","password_entry"],"path_text":"memory.password_entry","source":"file","type":"entry","value":{"entry":"MNEMO_NEO4J_PASSWORD","status":"configured"}},"url":{"default":null,"enum":[],"path":["memory","url"],"path_text":"memory.url","source":"file","type":"string","value":"http://localhost:7477"}},"orchestrator":{"backoff_base_seconds":{"default":60,"enum":[],"path":["orchestrator","backoff_base_seconds"],"path_text":"orchestrator.backoff_base_seconds","source":"default","type":"integer","value":60},"backoff_max_seconds":{"default":1800,"enum":[],"path":["orchestrator","backoff_max_seconds"],"path_text":"orchestrator.backoff_max_seconds","source":"default","type":"integer","value":1800},"interval_seconds":{"default":30,"enum":[],"path":["orchestrator","interval_seconds"],"path_text":"orchestrator.interval_seconds","source":"default","type":"integer","value":30},"max_chain_depth":{"default":3,"enum":[],"path":["orchestrator","max_chain_depth"],"path_text":"orchestrator.max_chain_depth","source":"default","type":"integer","value":3},"max_launches":{"default":3,"enum":[],"path":["orchestrator","max_launches"],"path_text":"orchestrator.max_launches","source":"default","type":"integer","value":3},"max_runs":{"default":1,"enum":[],"path":["orchestrator","max_runs"],"path_text":"orchestrator.max_runs","source":"file","type":"integer","value":1},"resume":{"default":["queued","decided","granted","unreachable"],"enum":[],"path":["orchestrator","resume"],"path_text":"orchestrator.resume","source":"file","type":"list","value":["decided","granted"]}},"plasticity":{"consolidate_above":{"default":10,"enum":[],"path":["plasticity","consolidate_above"],"path_text":"plasticity.consolidate_above","source":"file","type":"integer","value":10},"failure_rate":{"default":0.1,"enum":[],"path":["plasticity","failure_rate"],"path_text":"plasticity.failure_rate","source":"file","type":"number","value":0.1},"frozen":{"default":false,"enum":[],"path":["plasticity","frozen"],"path_text":"plasticity.frozen","source":"file","type":"boolean","value":true},"half_life_days":{"default":30,"enum":[],"path":["plasticity","half_life_days"],"path_text":"plasticity.half_life_days","source":"file","type":"integer","value":30},"initial_weight":{"default":0.2,"enum":[],"path":["plasticity","initial_weight"],"path_text":"plasticity.initial_weight","source":"file","type":"number","value":0.2},"max_learned_links":{"default":50,"enum":[],"path":["plasticity","max_learned_links"],"path_text":"plasticity.max_learned_links","source":"file","type":"integer","value":50},"max_new_pairs":{"default":5,"enum":[],"path":["plasticity","max_new_pairs"],"path_text":"plasticity.max_new_pairs","source":"file","type":"integer","value":5},"observed_rate":{"default":0.2,"enum":[],"path":["plasticity","observed_rate"],"path_text":"plasticity.observed_rate","source":"file","type":"number","value":0.2},"prune_below":{"default":0.02,"enum":[],"path":["plasticity","prune_below"],"path_text":"plasticity.prune_below","source":"file","type":"number","value":0.02},"reported_rate":{"default":0.05,"enum":[],"path":["plasticity","reported_rate"],"path_text":"plasticity.reported_rate","source":"file","type":"number","value":0.05}},"profiles":{"lfm3-1.7b-fast.card_cap":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","card_cap"],"path_text":"profiles.lfm3-1.7b-fast.card_cap","source":"file","type":"integer","value":4000},"lfm3-1.7b-fast.default_preset":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","default_preset"],"path_text":"profiles.lfm3-1.7b-fast.default_preset","source":"file","type":"string","value":"general"},"lfm3-1.7b-fast.keep_reasoning":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","keep_reasoning"],"path_text":"profiles.lfm3-1.7b-fast.keep_reasoning","source":"default","type":"boolean","value":false},"lfm3-1.7b-fast.key_entry":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","key_entry"],"path_text":"profiles.lfm3-1.7b-fast.key_entry","source":"file","type":"entry","value":{"entry":"MNEMO_LLM_API_KEY","status":"configured"}},"lfm3-1.7b-fast.kind":{"default":null,"enum":["chat","decision"],"path":["profiles","lfm3-1.7b-fast","kind"],"path_text":"profiles.lfm3-1.7b-fast.kind","source":"default","type":"string","value":"chat"},"lfm3-1.7b-fast.model":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","model"],"path_text":"profiles.lfm3-1.7b-fast.model","source":"file","type":"string","value":"montech/LFM3-1.7B-Q8_0"},"lfm3-1.7b-fast.no_fallback":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","no_fallback"],"path_text":"profiles.lfm3-1.7b-fast.no_fallback","source":"file","type":"boolean","value":true},"lfm3-1.7b-fast.overhead":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","overhead"],"path_text":"profiles.lfm3-1.7b-fast.overhead","source":"default","type":"integer","value":600},"lfm3-1.7b-fast.presets.general.temperature":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","presets","general","temperature"],"path_text":"profiles.lfm3-1.7b-fast.presets.general.temperature","source":"file","type":"number","value":0.1},"lfm3-1.7b-fast.request_size":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","request_size"],"path_text":"profiles.lfm3-1.7b-fast.request_size","source":"file","type":"integer","value":65536},"lfm3-1.7b-fast.reserved_output":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","reserved_output"],"path_text":"profiles.lfm3-1.7b-fast.reserved_output","source":"file","type":"integer","value":4096},"lfm3-1.7b-fast.slots":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","slots"],"path_text":"profiles.lfm3-1.7b-fast.slots","source":"file","type":"integer","value":2},"lfm3-1.7b-fast.thinking":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","thinking"],"path_text":"profiles.lfm3-1.7b-fast.thinking","source":"file","type":"boolean","value":false},"lfm3-1.7b-fast.url_entry":{"default":null,"enum":[],"path":["profiles","lfm3-1.7b-fast","url_entry"],"path_text":"profiles.lfm3-1.7b-fast.url_entry","source":"file","type":"entry","value":{"entry":"MNEMO_LLM_URL","status":"configured"}},"ornith-1.5-9b.card_cap":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","card_cap"],"path_text":"profiles.ornith-1.5-9b.card_cap","source":"file","type":"integer","value":4000},"ornith-1.5-9b.default_preset":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","default_preset"],"path_text":"profiles.ornith-1.5-9b.default_preset","source":"file","type":"string","value":"agentic"},"ornith-1.5-9b.keep_reasoning":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","keep_reasoning"],"path_text":"profiles.ornith-1.5-9b.keep_reasoning","source":"file","type":"boolean","value":false},"ornith-1.5-9b.key_entry":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","key_entry"],"path_text":"profiles.ornith-1.5-9b.key_entry","source":"file","type":"entry","value":{"entry":"MNEMO_LLM_API_KEY","status":"configured"}},"ornith-1.5-9b.kind":{"default":null,"enum":["chat","decision"],"path":["profiles","ornith-1.5-9b","kind"],"path_text":"profiles.ornith-1.5-9b.kind","source":"default","type":"string","value":"chat"},"ornith-1.5-9b.model":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","model"],"path_text":"profiles.ornith-1.5-9b.model","source":"file","type":"string","value":"montech/Ornith-1.5-9B-Q8_0"},"ornith-1.5-9b.no_fallback":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","no_fallback"],"path_text":"profiles.ornith-1.5-9b.no_fallback","source":"file","type":"boolean","value":true},"ornith-1.5-9b.overhead":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","overhead"],"path_text":"profiles.ornith-1.5-9b.overhead","source":"default","type":"integer","value":600},"ornith-1.5-9b.presets.agentic.temperature":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","presets","agentic","temperature"],"path_text":"profiles.ornith-1.5-9b.presets.agentic.temperature","source":"file","type":"number","value":0.1},"ornith-1.5-9b.presets.math.temperature":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","presets","math","temperature"],"path_text":"profiles.ornith-1.5-9b.presets.math.temperature","source":"file","type":"number","value":1.0},"ornith-1.5-9b.presets.math.top_p":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","presets","math","top_p"],"path_text":"profiles.ornith-1.5-9b.presets.math.top_p","source":"file","type":"number","value":0.95},"ornith-1.5-9b.request_size":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","request_size"],"path_text":"profiles.ornith-1.5-9b.request_size","source":"file","type":"integer","value":65536},"ornith-1.5-9b.reserved_output":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","reserved_output"],"path_text":"profiles.ornith-1.5-9b.reserved_output","source":"file","type":"integer","value":8192},"ornith-1.5-9b.slots":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","slots"],"path_text":"profiles.ornith-1.5-9b.slots","source":"file","type":"integer","value":2},"ornith-1.5-9b.thinking":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","thinking"],"path_text":"profiles.ornith-1.5-9b.thinking","source":"file","type":"boolean","value":true},"ornith-1.5-9b.url_entry":{"default":null,"enum":[],"path":["profiles","ornith-1.5-9b","url_entry"],"path_text":"profiles.ornith-1.5-9b.url_entry","source":"file","type":"entry","value":{"entry":"MNEMO_LLM_URL","status":"configured"}}},"read_only":false,"sources":{"0.name":{"default":null,"enum":[],"path":["sources","0","name"],"path_text":"sources.0.name","source":"file","type":"string","value":"code"},"0.password_entry":{"default":null,"enum":[],"path":["sources","0","password_entry"],"path_text":"sources.0.password_entry","source":"file","type":"entry","value":{"entry":"MNEMO_CODE_NEO4J_PASSWORD","status":"configured"}},"0.projects":{"default":[],"enum":[],"path":["sources","0","projects"],"path_text":"sources.0.projects","source":"file","type":"list","value":["graphos-studio","Graphos","poc-graphos"]},"0.url":{"default":null,"enum":[],"path":["sources","0","url"],"path_text":"sources.0.url","source":"file","type":"string","value":"http://localhost:7474"}},"space":{"default":null,"enum":[],"path":["space"],"path_text":"space","source":"file","type":"string","value":"graphos-studio"},"tool_manifests":{"default":[],"enum":[],"path":["tool_manifests"],"path_text":"tool_manifests","source":"file","type":"list","value":["tools.yaml"]},"trace":{"max_bytes_per_call":{"default":262144,"enum":[],"path":["trace","max_bytes_per_call"],"path_text":"trace.max_bytes_per_call","source":"file","type":"integer","value":262144},"max_bytes_per_step":{"default":2097152,"enum":[],"path":["trace","max_bytes_per_step"],"path_text":"trace.max_bytes_per_step","source":"file","type":"integer","value":2097152},"mode":{"default":"sizes","enum":["off","sizes","content"],"path":["trace","mode"],"path_text":"trace.mode","source":"file","type":"string","value":"content"},"retain_days":{"default":7,"enum":[],"path":["trace","retain_days"],"path_text":"trace.retain_days","source":"file","type":"integer","value":90}},"walk":{"about_factor":{"default":0.5,"enum":[],"path":["walk","about_factor"],"path_text":"walk.about_factor","source":"file","type":"number","value":0.5},"depth":{"default":2,"enum":[],"path":["walk","depth"],"path_text":"walk.depth","source":"file","type":"integer","value":2},"floor":{"default":0.05,"enum":[],"path":["walk","floor"],"path_text":"walk.floor","source":"file","type":"number","value":0.05},"import_factor":{"default":0.5,"enum":[],"path":["walk","import_factor"],"path_text":"walk.import_factor","source":"file","type":"number","value":0.5}}}
"""


{-| A preview whose changed paths need both a console and an orchestrator restart, derived; it has no `changed_paths`, like an older console's answer.
-}
configPreviewTwoScopesJson : String
configPreviewTwoScopesJson =
    """
{"changed":["console.spaces","delegates.studio-agent.slots"],"diff":"--- /srv/mnemo/config.yaml\\n+++ /srv/mnemo/config.yaml (proposed)\\n@@ -10,7 +10,7 @@\\n trace:\\n   mode: content\\n   max_bytes_per_call: 262144\\n-  retain_days: 90\\n+  retain_days: 91\\n concurrency: 1\\n","errors":[],"restart":["console","orchestrators"],"warnings":[],"yaml":"console:\\n  spaces:\\n  - graphos-studio\\n  - homelab\\n"}
"""


{-| A preview whose changed fields no running process reads: `restart` is `["none"]`; derived, no `changed_paths`.
-}
configPreviewRestartNoneJson : String
configPreviewRestartNoneJson =
    """
{"changed":["linear.token_entry"],"diff":"--- /srv/mnemo/config.yaml\\n+++ /srv/mnemo/config.yaml (proposed)\\n@@ -10,7 +10,7 @@\\n trace:\\n   mode: content\\n   max_bytes_per_call: 262144\\n-  retain_days: 90\\n+  retain_days: 91\\n concurrency: 1\\n","errors":[],"restart":["none"],"warnings":[],"yaml":"trace:\\n  retain_days: 91\\n"}
"""


{-| A `400` of preview or apply: a path the leaf table does not name; the body is `jsonError`'s.
-}
configRefusalUnknownPathJson : String
configRefusalUnknownPathJson =
    """
{"error":"not a configuration leaf: nope.path"}
"""


{-| A `503` of apply on a console that has no write environment (`withWrite`); derived from the handler's message.
-}
configApplyReadOnlyJson : String
configApplyReadOnlyJson =
    """
{"error":"this console has no write environment"}
"""


{-| A `503` of apply after the file was written: the audit record failed (`configApply`); derived from the handler's message.
-}
configApplyWrittenNotRecordedJson : String
configApplyWrittenNotRecordedJson =
    """
{"error":"the configuration was written, but the change cannot be recorded: the store refused the node"}
"""


{-| Copy of the poc-graphos file `mnemo/test/fixtures/console-api/approvals.json`
(`console-approvals`, poc-graphos #116), in
`tests/Mnemo/fixtures/console-approvals/approvals.json`: `GET /api/approvals` with
a run step (`approve-s1` of `dev-c`, pull request 87 with a failed check, plan
files at the head) and a delivery gate (`SOL-2` `w3`, `since` unknown).
-}
approvalsJson : String
approvalsJson =
    """{"approvals":[{"approve":{"available":true,"body":{"by":"\\u003cname\\u003e"},"body_kind":"form","headers":{"Accept":"application/json","X-CSRF-Token":"\\u003ccsrf of /api/session\\u003e"},"method":"POST","path":"/inbox/steprun%7Cpoc%7Cr1%2Fapprove-s1%2F-%2F1/approve","reason":null,"select_space":null},"change":"c","effect":{"text":"Approving lets the run pass approve-s1 and go on with merge-s1, then done.","unblocks":["merge-s1","done"]},"evidence":[{"at":"2026-12-01T10:12:00Z","by":"mnemo step run","detail":"pull request #87 (c-s1)","name":"pr-s1","source":"step","status":"passed","url":null},{"at":"2026-12-01T10:12:00Z","by":"mnemo step run","detail":"ci not green: the checks of GitHub are failed (token [redacted])","name":"ci-s1","source":"step","status":"passed","url":null},{"at":null,"by":"GitHub checks","detail":"acme/repo#87","name":"test","source":"check","status":"failed","url":"https://github.com/acme/repo/actions/runs/1"}],"id":"run:steprun|poc|r1/approve-s1/-/1","kind":"run_step","links":{"run":"/api/runs/run%7Cpoc%7Cr1","run_graph":"/api/runs/run%7Cpoc%7Cr1/graph","step_run":"/api/step-runs/steprun%7Cpoc%7Cr1%2Fapprove-s1%2F-%2F1","step_run_log":"/api/step-runs/steprun%7Cpoc%7Cr1%2Fapprove-s1%2F-%2F1","step_run_page":"/step-runs/steprun%7Cpoc%7Cr1%2Fapprove-s1%2F-%2F1"},"open_points":{"checks":["acme/repo#87: review missing","acme/repo#87: failed check test"],"person_tasks":["3.1 run it against the real gh"],"tasks":["2.1 write the route"]},"plan_files":{"change":"c","files":[{"name":"proposal.md","path":"openspec/changes/c/proposal.md","url":"https://github.com/acme/repo/blob/abc1234/openspec/changes/c/proposal.md"},{"name":"design.md","path":"openspec/changes/c/design.md","url":"https://github.com/acme/repo/blob/abc1234/openspec/changes/c/design.md"},{"name":"tasks.md","path":"openspec/changes/c/tasks.md","url":"https://github.com/acme/repo/blob/abc1234/openspec/changes/c/tasks.md"},{"name":"left-to-a-person.md","path":"openspec/changes/c/left-to-a-person.md","url":"https://github.com/acme/repo/blob/abc1234/openspec/changes/c/left-to-a-person.md"},{"name":"specs/console/spec.md","path":"openspec/changes/c/specs/console/spec.md","url":"https://github.com/acme/repo/blob/abc1234/openspec/changes/c/specs/console/spec.md"}],"head":"abc1234","source":"local"},"prompt":"Read the pull request.","pull_requests":[{"ci":"failed","head":"abc1234","mergeable":true,"merged":false,"number":87,"repo":"acme/repo","state":"OPEN","title":"Worktree of the delivery","url":"https://github.com/acme/repo/pull/87","verdict":null}],"refuse":null,"run":"run|poc|r1","since":"2026-12-01T10:12:00Z","space":"poc","step":"approve-s1","step_run":"steprun|poc|r1/approve-s1/-/1","summary":null,"title":"dev-c / approve-s1","unavailable":{"refuse":"no gate records a refusal: approving is the only decision a gate takes, so a person who disagrees leaves it pending","summary":"no model summary is generated: it is a later change, and nothing is invented in its place"},"workflow":"dev-c"},{"approval":"w3","approve":{"available":true,"body":{"by":"\\u003cname\\u003e"},"body_kind":"json","headers":{"Accept":"application/json","X-CSRF-Token":"\\u003ccsrf of /api/session\\u003e"},"method":"POST","path":"/api/deliveries/SOL-2/approvals/w3","reason":null,"select_space":null},"delivery":"SOL-2","effect":{"text":"Approving w3 lets SOL-2 pass the step wt; nothing is merged or started by the approval itself.","unblocks":["wt"]},"evidence":[{"at":"2026-12-01T10:00:04Z","by":"walker","detail":null,"name":"s0: record","source":"event","status":"recorded s0","url":null}],"gates":"wt","id":"delivery:poc:SOL-2:w3","kind":"delivery_gate","links":{"delivery":"/api/deliveries/SOL-2"},"open_points":{"checks":["acme/repo#7: review missing","acme/repo#7: checks still running or absent (pending)"],"person_tasks":null,"tasks":null},"plan_files":null,"pull_requests":[{"ci":"pending","head":null,"mergeable":true,"merged":false,"number":7,"repo":"acme/repo","state":"OPEN","title":"Worktree of the delivery","url":"https://github.com/acme/repo/pull/7","verdict":null}],"refuse":null,"since":null,"space":"poc","summary":null,"title":"W.3. Approbation","unavailable":{"open_points.person_tasks":"a delivery gate has no left-to-a-person.md of its own","open_points.tasks":"a delivery gate has no tasks.md of its own","plan_files":"the GitHub sync linked no OpenSpec change to this delivery","refuse":"no gate records a refusal: approving is the only decision a gate takes, so a person who disagrees leaves it pending","since":"a delivery records no time for reaching a gate, only for approving it","summary":"no model summary is generated: it is a later change, and nothing is invented in its place"}}],"count":2,"digest":"92a56fb29346a26f5925ac9c5009c670","issue_proposals":[],"library_proposals":[],"spaces":[{"count":2,"error":null,"space":"poc"}]}
"""


{-| Copy of the poc-graphos file `mnemo/test/fixtures/console-api/workflow-backlog.json`
(`console-workflow-backlog`, poc-graphos #119), in
`tests/Mnemo/fixtures/console-backlog/workflow-backlog.json`: `GET
/api/workflows/backlog` with five workflows of `poc`: `hlib-build-a` (a passed,
a failed and a queued run), `hlib-build-b` (never started, requires `a`, which
passed), `hlib-build-c` (its only run cancelled), `hlib-build-d` (never started,
blocked by `c`) and `mnemo-plan` (never started, no change).
-}
backlogJson : String
backlogJson =
    """{"counts":{"all_cancelled":1,"never_started":3,"workflows":5},"digest":"3a9f31122b40fe8fa276d2c0908d4248","workflows":[{"all_cancelled":false,"available":true,"blocked":false,"change":"a","created":null,"description":"Build hlib-build-a","last_run":{"run":"run|poc|r3","started":"2026-12-01T08:14:00Z","status":"queued"},"never_started":false,"params":[],"queued_by":[],"reason":null,"requires":[],"runs":{"abandoned":0,"cancelled":0,"failed":1,"passed":1,"queued":1,"running":0,"stopped":0,"total":3,"waiting":0},"source":null,"workflow":"hlib-build-a"},{"all_cancelled":false,"available":true,"blocked":false,"change":"b","created":null,"description":"Build hlib-build-b","last_run":null,"never_started":true,"params":[],"queued_by":["hlib-build-a"],"reason":null,"requires":[{"last_status":"queued","passed":true,"workflow":"hlib-build-a"}],"runs":{"abandoned":0,"cancelled":0,"failed":0,"passed":0,"queued":0,"running":0,"stopped":0,"total":0,"waiting":0},"source":null,"workflow":"hlib-build-b"},{"all_cancelled":true,"available":true,"blocked":false,"change":"c","created":null,"description":"Build hlib-build-c","last_run":{"run":"run|poc|r4","started":"2026-12-01T08:18:00Z","status":"cancelled"},"never_started":false,"params":[],"queued_by":[],"reason":null,"requires":[],"runs":{"abandoned":0,"cancelled":1,"failed":0,"passed":0,"queued":0,"running":0,"stopped":0,"total":1,"waiting":0},"source":null,"workflow":"hlib-build-c"},{"all_cancelled":false,"available":true,"blocked":true,"change":"d","created":null,"description":"Build hlib-build-d","last_run":null,"never_started":true,"params":[],"queued_by":[],"reason":null,"requires":[{"last_status":"cancelled","passed":false,"workflow":"hlib-build-c"}],"runs":{"abandoned":0,"cancelled":0,"failed":0,"passed":0,"queued":0,"running":0,"stopped":0,"total":0,"waiting":0},"source":null,"workflow":"hlib-build-d"},{"all_cancelled":false,"available":true,"blocked":false,"change":null,"created":null,"description":"Build mnemo-plan","last_run":null,"never_started":true,"params":[],"queued_by":[],"reason":null,"requires":[],"runs":{"abandoned":0,"cancelled":0,"failed":0,"passed":0,"queued":0,"running":0,"stopped":0,"total":0,"waiting":0},"source":null,"workflow":"mnemo-plan"}]}"""


{-| Byte copy of the poc-graphos file `mnemo/test/fixtures/console-api/chat-models.json`
(`console-chat`, poc-graphos #125), in `tests/Mnemo/fixtures/console-chat/chat-models.json`:
`GET /api/chat/models`.
-}
chatModelsJson : String
chatModelsJson =
    """{"default":"claude-sonnet","limits":{"max_tokens":5000,"max_tool_bytes":2000,"max_tool_calls":3},"models":[{"context":32768,"id":"small","model":"small-model","source":"profile","tools":true},{"context":200000,"id":"claude-sonnet","model":"claude-sonnet","price":{"input":3,"output":15},"source":"litellm","tools":true},{"context":8192,"id":"local-no-tools","model":"local-no-tools","source":"litellm","tools":false}],"space":"poc"}
"""


{-| Byte copy of the poc-graphos file `mnemo/test/fixtures/console-api/chat-stream.txt`,
in `tests/Mnemo/fixtures/console-chat/chat-stream.txt`: the Server-Sent Events of
`POST /api/chat` for one tool call and an answer. Text, not JSON.
-}
chatStreamText : String
chatStreamText =
    """event: start
data: {"model":"claude-sonnet","tools":true}

event: tool_call
data: {"arguments":{"run":"run|poc|r1"},"id":"call-1","name":"get_run"}

event: tool_result
data: {"bytes":479,"id":"call-1","name":"get_run","ok":true,"truncated":false}

event: delta
data: {"text":"The run run|poc|r1 is the one to look at."}

event: citation
data: {"href":"/runs/run%7Cpoc%7Cr1","key":"run|poc|r1","kind":"run"}

event: usage
data: {"completion_tokens":70,"cost":4.35e-3,"model_calls":2,"prompt_tokens":1100,"tool_calls":1,"total_tokens":1170}

event: done
data: {}

"""


{-| `mnemo-trace-links`: `GET /api/step-runs/<step-run>` with `trace_id` and `span_id` and `grafana_url: null` (no template), a byte copy of poc-graphos
`mnemo/test/fixtures/console-api/step-run.json` (`console-trace-links`, #128), in
`tests/Mnemo/fixtures/console-trace/step-run.json`. A `\\u0026` here is the JSON escape of the file, doubled for Elm.
-}
consoleTraceStepRunJson : String
consoleTraceStepRunJson =
    """{"answered":null,"approval":null,"attempt":1,"card":[{"how":"the first candidate","key":"step|poc|w-passed/a","rank":1,"reason":"the first candidate","score":1,"tier":1,"tokens":10,"type":"shown","via":[]},{"how":"step → fact","key":"fact|poc|left","reason":"no space","score":0.4,"tier":null,"tokens":12,"type":"left_out","via":["step|poc|w-passed/a","fact|poc|left"]}],"card_tokens":10,"changes":null,"cwd":null,"digest":"a50b4052c40ffac2aed1680f30cd838d","ended":"2026-11-22T01:00:00Z","evidence_checks":[],"grafana_url":null,"grants":[],"item":null,"key":"steprun|poc|passed-1/a/-/1","log":{"bytes":71,"stderr":"warning: one file was skipped\\n","stdout":"built 3 files\\n","truncated":{"stderr":false,"stdout":false}},"output":null,"page":"/step-runs/steprun%7Cpoc%7Cpassed-1%2Fa%2F-%2F1","prompt_tokens":null,"reason":null,"run":"run|poc|passed-1","span_id":"1189308834b178ab","started":"2026-11-22T00:00:00Z","status":"passed","step":"a","trace":null,"trace_id":"8be981e8a9268ba0786bcaf6bb3cea2a"}
"""


{-| `mnemo-trace-links`: the same with a Grafana template and Lens tracing configured: `grafana_url` set, a byte copy of poc-graphos
`mnemo/test/fixtures/console-api/step-run-grafana.json` (`console-trace-links`, #128), in
`tests/Mnemo/fixtures/console-trace/step-run-grafana.json`. A `\\u0026` here is the JSON escape of the file, doubled for Elm.
-}
consoleTraceStepRunGrafanaJson : String
consoleTraceStepRunGrafanaJson =
    """{"answered":null,"approval":null,"attempt":1,"card":[],"card_tokens":null,"changes":null,"cwd":null,"digest":"a2e8a10471775eec58263b8939cef187","ended":"2026-12-22T00:00:00Z","evidence_checks":[],"grafana_url":"https://grafana.example/explore?left=%7B%22queries%22:%5B%7B%22query%22:%2273a8faca0f5c388700c8bfbead9a95bd%22%7D%5D%7D\\u0026span=d17dac5d59470d37","grants":[],"item":null,"key":"steprun|poc|r1/think/-/1","log":null,"output":null,"page":"/step-runs/steprun%7Cpoc%7Cr1%2Fthink%2F-%2F1","prompt_tokens":null,"reason":null,"run":"run|poc|r1","span_id":"d17dac5d59470d37","started":"2026-12-22T00:00:00Z","status":"passed","step":"think","trace":null,"trace_id":"73a8faca0f5c388700c8bfbead9a95bd"}
"""


{-| `mnemo-trace-links`: `GET /api/trace/health` of a process that pushed nothing, a byte copy of poc-graphos
`mnemo/test/fixtures/console-api/trace-health.json` (`console-trace-links`, #128), in
`tests/Mnemo/fixtures/console-trace/trace-health.json`. A `\\u0026` here is the JSON escape of the file, doubled for Elm.
-}
traceHealthJson : String
traceHealthJson =
    """{"digest":"b500fdfd0a705380e3728319bc033853","dir":null,"grafana":{"configured":true},"max_bytes_per_call":262144,"max_bytes_per_step":2097152,"mode":"sizes","retain_days":7,"scope":"process","sinks":{"collector":{"configured":false,"last_failure":null,"last_success":null},"lens":{"configured":true,"last_failure":null,"last_success":null}}}
"""


{-| `console-issue-proposals/issue-proposals.json`.
-}
issueProposalsJson : String
issueProposalsJson =
    """{"counts":{"created":0,"discarded":0,"proposed":2},"digest":"01aa4403605745630b28330d4037ebf0","proposals":[{"body":"The build fails on GHC 9.8.","decided_at":null,"decided_by":null,"evidence":["lib.hs:3"],"id":"p-39f7f949135d","issue_number":null,"issue_url":null,"labels":["from-agent"],"mode":"propose","proposed_at":"2026-12-22T00:00:00Z","reason":null,"repo":"acme/lib","run":"r1","status":"proposed","step":"think","step_run":"steprun|poc|r1/think/-/1","title":"Build fails on GHC 9.8"},{"body":"The build fails on GHC 9.8.","decided_at":null,"decided_by":null,"evidence":["lib.hs:3"],"id":"p-abdcf25c82a1","issue_number":null,"issue_url":null,"labels":[],"mode":"create","proposed_at":"2026-12-22T00:00:00Z","reason":null,"repo":"acme/auto","run":"r1","status":"proposed","step":"think","step_run":"steprun|poc|r1/think/-/1","title":"Missing export in the Prelude shim"}],"space":"poc","targets":[{"labels":["from-agent"],"mode":"propose","repo":"acme/lib"},{"labels":[],"mode":"create","repo":"acme/auto"}]}
"""


{-| `console-issue-proposals/step-run-issue-proposals.json`.
-}
stepRunIssueProposalsJson : String
stepRunIssueProposalsJson =
    """{"proposals":[{"body":"The build fails on GHC 9.8.","decided_at":null,"decided_by":null,"evidence":["lib.hs:3"],"id":"p-39f7f949135d","issue_number":null,"issue_url":null,"labels":["from-agent"],"mode":"propose","proposed_at":"2026-12-22T00:00:00Z","reason":null,"repo":"acme/lib","run":"r1","status":"proposed","step":"think","step_run":"steprun|poc|r1/think/-/1","title":"Build fails on GHC 9.8"}],"step_run":"steprun|poc|r1/think/-/1"}
"""


{-| `console-issue-proposals/issue-proposal-similar.json`.
-}
issueProposalSimilarJson : String
issueProposalSimilarJson =
    """{"proposal":"p-39f7f949135d","repo":"acme/lib","similar":[{"number":3,"title":"Build fails on GHC 9.8","url":"https://github.com/acme/lib/issues/3"}]}
"""


{-| `console-issue-proposals/issue-proposal-created.json`.
-}
issueProposalCreatedJson : String
issueProposalCreatedJson =
    """{"body":"The build fails on GHC 9.8.","decided_at":"2026-12-22T00:00:00Z","decided_by":"ana","evidence":["lib.hs:3"],"id":"p-39f7f949135d","issue_number":7,"issue_url":"https://github.com/acme/lib/issues/7","labels":["from-agent"],"mode":"propose","proposed_at":"2026-12-22T00:00:00Z","reason":null,"repo":"acme/lib","run":"r1","status":"created","step":"think","step_run":"steprun|poc|r1/think/-/1","title":"Build fails on GHC 9.8"}
"""


{-| `console-issue-proposals/issue-proposal-decided.json`.
-}
issueProposalDecidedJson : String
issueProposalDecidedJson =
    """{"error":"the proposal p-39f7f949135d is already created by ana: https://github.com/acme/lib/issues/7","proposal":{"body":"The build fails on GHC 9.8.","decided_at":"2026-12-22T00:00:00Z","decided_by":"ana","evidence":["lib.hs:3"],"id":"p-39f7f949135d","issue_number":7,"issue_url":"https://github.com/acme/lib/issues/7","labels":["from-agent"],"mode":"propose","proposed_at":"2026-12-22T00:00:00Z","reason":null,"repo":"acme/lib","run":"r1","status":"created","step":"think","step_run":"steprun|poc|r1/think/-/1","title":"Build fails on GHC 9.8"}}
"""


{-| `console-issue-proposals/issue-proposal-create-similar.json`.
-}
issueProposalCreateSimilarJson : String
issueProposalCreateSimilarJson =
    """{"error":"1 open issue(s) look like this proposal: #3 Build fails on GHC 9.8; nothing was created. Create it anyway only after reading them.","similar":[{"number":3,"title":"Build fails on GHC 9.8","url":"https://github.com/acme/lib/issues/3"}]}
"""


{-| `console-issue-proposals/issue-proposal-discarded.json`.
-}
issueProposalDiscardedJson : String
issueProposalDiscardedJson =
    """{"body":"The build fails on GHC 9.8.","decided_at":"2026-12-22T00:00:00Z","decided_by":"ana","evidence":["lib.hs:3"],"id":"p-39f7f949135d","issue_number":null,"issue_url":null,"labels":["from-agent"],"mode":"propose","proposed_at":"2026-12-22T00:00:00Z","reason":"known problem","repo":"acme/lib","run":"r1","status":"discarded","step":"think","step_run":"steprun|poc|r1/think/-/1","title":"Build fails on GHC 9.8"}
"""


{-| `console-issue-proposals/approvals-issue-proposals.json`.
-}
approvalsIssueProposalsJson : String
approvalsIssueProposalsJson =
    """{"approvals":[],"count":0,"digest":"e77efdd4483f87cbbdde909d9ee7d8fc","issue_proposals":[{"body":"The build fails on GHC 9.8.","decided_at":null,"decided_by":null,"evidence":["lib.hs:3"],"id":"p-39f7f949135d","issue_number":null,"issue_url":null,"labels":["from-agent"],"mode":"propose","proposed_at":"2026-12-22T00:00:00Z","reason":null,"repo":"acme/lib","run":"r1","space":"poc","status":"proposed","step":"think","step_run":"steprun|poc|r1/think/-/1","title":"Build fails on GHC 9.8"}],"library_proposals":[],"spaces":[{"count":0,"error":null,"space":"poc"}]}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config-space.json` (`console-space-config`, poc-graphos #133): `GET /api/config?space=hlibs`: a served space with a file of its own, the same view plus `config_file`.
-}
configSpaceJson : String
configSpaceJson =
    """
{"concurrency":{"default":1,"enum":[],"path":["concurrency"],"path_text":"concurrency","source":"default","type":"integer","value":1},"config_file":{"modified":"<modified>","own":false,"path":"/home/user/projects/hlibs.yaml","reason":null,"space":"hlibs"},"console":{"host":{"default":"127.0.0.1","enum":[],"path":["console","host"],"path_text":"console.host","source":"default","type":"string","value":"127.0.0.1"},"poll_seconds":{"default":2,"enum":[],"path":["console","poll_seconds"],"path_text":"console.poll_seconds","source":"default","type":"integer","value":2},"port":{"default":7480,"enum":[],"path":["console","port"],"path_text":"console.port","source":"default","type":"integer","value":7480},"spaces":{"default":["hlibs"],"enum":[],"path":["console","spaces"],"path_text":"console.spaces","source":"default","type":"list","value":["hlibs"]},"token_entry":{"default":"MNEMO_CONSOLE_TOKEN","enum":[],"path":["console","token_entry"],"path_text":"console.token_entry","source":"default","type":"entry","value":{"entry":"MNEMO_CONSOLE_TOKEN","status":"missing"}}},"default_profile":{"default":null,"enum":[],"path":["default_profile"],"path_text":"default_profile","source":"file","type":"string","value":"local"},"delegates":{},"delivery":{},"hash":"bd9a78262e7c978c1c6cef90bc2707db","linear":{"token_entry":{"default":"LINEAR_ACCESS_TOKEN","enum":[],"path":["linear","token_entry"],"path_text":"linear.token_entry","source":"default","type":"entry","value":{"entry":"LINEAR_ACCESS_TOKEN","status":"missing"}}},"memory":{"password_entry":{"default":null,"enum":[],"path":["memory","password_entry"],"path_text":"memory.password_entry","source":"file","type":"entry","value":{"entry":"MNEMO_NEO4J_PASSWORD","status":"configured"}},"url":{"default":null,"enum":[],"path":["memory","url"],"path_text":"memory.url","source":"file","type":"string","value":"http://127.0.0.1:1"}},"orchestrator":{"abandoned_grace_seconds":{"default":600,"enum":[],"path":["orchestrator","abandoned_grace_seconds"],"path_text":"orchestrator.abandoned_grace_seconds","source":"default","type":"integer","value":600},"backoff_base_seconds":{"default":60,"enum":[],"path":["orchestrator","backoff_base_seconds"],"path_text":"orchestrator.backoff_base_seconds","source":"default","type":"integer","value":60},"backoff_max_seconds":{"default":1800,"enum":[],"path":["orchestrator","backoff_max_seconds"],"path_text":"orchestrator.backoff_max_seconds","source":"default","type":"integer","value":1800},"interval_seconds":{"default":30,"enum":[],"path":["orchestrator","interval_seconds"],"path_text":"orchestrator.interval_seconds","source":"default","type":"integer","value":30},"max_chain_depth":{"default":3,"enum":[],"path":["orchestrator","max_chain_depth"],"path_text":"orchestrator.max_chain_depth","source":"default","type":"integer","value":3},"max_launches":{"default":3,"enum":[],"path":["orchestrator","max_launches"],"path_text":"orchestrator.max_launches","source":"default","type":"integer","value":3},"max_runs":{"default":1,"enum":[],"path":["orchestrator","max_runs"],"path_text":"orchestrator.max_runs","source":"default","type":"integer","value":1},"resume":{"default":["queued","decided","granted","unreachable"],"enum":[],"path":["orchestrator","resume"],"path_text":"orchestrator.resume","source":"default","type":"list","value":["queued","decided","granted","unreachable"]}},"plasticity":{"consolidate_above":{"default":10,"enum":[],"path":["plasticity","consolidate_above"],"path_text":"plasticity.consolidate_above","source":"default","type":"integer","value":10},"failure_rate":{"default":0.1,"enum":[],"path":["plasticity","failure_rate"],"path_text":"plasticity.failure_rate","source":"default","type":"number","value":0.1},"frozen":{"default":false,"enum":[],"path":["plasticity","frozen"],"path_text":"plasticity.frozen","source":"default","type":"boolean","value":false},"half_life_days":{"default":30,"enum":[],"path":["plasticity","half_life_days"],"path_text":"plasticity.half_life_days","source":"default","type":"number","value":30},"initial_weight":{"default":0.2,"enum":[],"path":["plasticity","initial_weight"],"path_text":"plasticity.initial_weight","source":"default","type":"number","value":0.2},"max_learned_links":{"default":50,"enum":[],"path":["plasticity","max_learned_links"],"path_text":"plasticity.max_learned_links","source":"default","type":"integer","value":50},"max_new_pairs":{"default":5,"enum":[],"path":["plasticity","max_new_pairs"],"path_text":"plasticity.max_new_pairs","source":"default","type":"integer","value":5},"observed_rate":{"default":0.2,"enum":[],"path":["plasticity","observed_rate"],"path_text":"plasticity.observed_rate","source":"default","type":"number","value":0.2},"prune_below":{"default":2.0e-2,"enum":[],"path":["plasticity","prune_below"],"path_text":"plasticity.prune_below","source":"default","type":"number","value":2.0e-2},"reported_rate":{"default":5.0e-2,"enum":[],"path":["plasticity","reported_rate"],"path_text":"plasticity.reported_rate","source":"default","type":"number","value":5.0e-2}},"profiles":{"local.card_cap":{"default":null,"enum":[],"path":["profiles","local","card_cap"],"path_text":"profiles.local.card_cap","source":"file","type":"integer","value":1000},"local.default_preset":{"default":null,"enum":[],"path":["profiles","local","default_preset"],"path_text":"profiles.local.default_preset","source":"file","type":"string","value":"plain"},"local.keep_reasoning":{"default":false,"enum":[],"path":["profiles","local","keep_reasoning"],"path_text":"profiles.local.keep_reasoning","source":"default","type":"boolean","value":false},"local.kind":{"default":"chat","enum":["chat","decision"],"path":["profiles","local","kind"],"path_text":"profiles.local.kind","source":"default","type":"string","value":"chat"},"local.model":{"default":null,"enum":[],"path":["profiles","local","model"],"path_text":"profiles.local.model","source":"file","type":"string","value":"test-model"},"local.no_fallback":{"default":false,"enum":[],"path":["profiles","local","no_fallback"],"path_text":"profiles.local.no_fallback","source":"default","type":"boolean","value":false},"local.overhead":{"default":600,"enum":[],"path":["profiles","local","overhead"],"path_text":"profiles.local.overhead","source":"default","type":"integer","value":600},"local.presets.plain.temperature":{"default":null,"enum":[],"path":["profiles","local","presets","plain","temperature"],"path_text":"profiles.local.presets.plain.temperature","source":"file","type":"number","value":0.1},"local.request_size":{"default":null,"enum":[],"path":["profiles","local","request_size"],"path_text":"profiles.local.request_size","source":"file","type":"integer","value":4096},"local.reserved_output":{"default":null,"enum":[],"path":["profiles","local","reserved_output"],"path_text":"profiles.local.reserved_output","source":"file","type":"integer","value":512},"local.slots":{"default":1,"enum":[],"path":["profiles","local","slots"],"path_text":"profiles.local.slots","source":"default","type":"integer","value":1},"local.thinking":{"default":true,"enum":[],"path":["profiles","local","thinking"],"path_text":"profiles.local.thinking","source":"default","type":"boolean","value":true},"local.url":{"default":null,"enum":[],"path":["profiles","local","url"],"path_text":"profiles.local.url","source":"file","type":"string","value":"http://127.0.0.1:1"}},"read_only":false,"sources":{},"space":{"default":null,"enum":[],"path":["space"],"path_text":"space","source":"file","type":"string","value":"hlibs"},"tool_manifests":{"default":[],"enum":[],"path":["tool_manifests"],"path_text":"tool_manifests","source":"default","type":"list","value":[]},"trace":{"max_bytes_per_call":{"default":262144,"enum":[],"path":["trace","max_bytes_per_call"],"path_text":"trace.max_bytes_per_call","source":"default","type":"integer","value":262144},"max_bytes_per_step":{"default":2097152,"enum":[],"path":["trace","max_bytes_per_step"],"path_text":"trace.max_bytes_per_step","source":"default","type":"integer","value":2097152},"mode":{"default":"sizes","enum":["off","sizes","content"],"path":["trace","mode"],"path_text":"trace.mode","source":"file","type":"string","value":"sizes"},"retain_days":{"default":7,"enum":[],"path":["trace","retain_days"],"path_text":"trace.retain_days","source":"file","type":"integer","value":7}},"walk":{"about_factor":{"default":0.5,"enum":[],"path":["walk","about_factor"],"path_text":"walk.about_factor","source":"default","type":"number","value":0.5},"depth":{"default":2,"enum":[],"path":["walk","depth"],"path_text":"walk.depth","source":"default","type":"integer","value":2},"floor":{"default":5.0e-2,"enum":[],"path":["walk","floor"],"path_text":"walk.floor","source":"default","type":"number","value":5.0e-2},"import_factor":{"default":0.5,"enum":[],"path":["walk","import_factor"],"path_text":"walk.import_factor","source":"default","type":"number","value":0.5}}}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config-space-none.json` (`console-space-config`, poc-graphos #133): `GET /api/config?space=homelab`: a served space with no file, `200`, read-only, no leaf, with a reason.
-}
configSpaceNoneJson : String
configSpaceNoneJson =
    """
{"config_file":{"modified":"<modified>","own":false,"path":null,"reason":"this space has no configuration file of its own: add console.config_files.homelab to the configuration","space":"homelab"},"read_only":true}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config-space-refused.json` (`console-space-config`, poc-graphos #133): the `422` of a preview or an apply for a space with no file.
-}
configSpaceRefusedJson : String
configSpaceRefusedJson =
    """
{"error":"this space has no configuration file of its own: add console.config_files.homelab to the configuration"}
"""


{-| Byte copy of poc-graphos `mnemo/test/fixtures/console-api/config-space-apply.json` (`console-space-config`, poc-graphos #133): the answer of an apply with `space: hlibs`: the plan plus the file written.
-}
configSpaceApplyJson : String
configSpaceApplyJson =
    """
{"changed":["trace.retain_days"],"changed_paths":[["trace","retain_days"]],"config_file":{"path":"/home/user/projects/hlibs.yaml","space":"hlibs"},"diff":"--- /home/user/projects/hlibs.yaml\\n+++ /home/user/projects/hlibs.yaml (proposed)\\n@@ -1,16 +1,16 @@\\n # the hub's own comment\\n space: hlibs\\n memory: {url: \\"http://127.0.0.1:1\\", password_entry: MNEMO_NEO4J_PASSWORD}\\n default_profile: local\\n profiles:\\n   local:\\n     url: \\"http://127.0.0.1:1\\"\\n     model: test-model\\n     request_size: 4096\\n     reserved_output: 512\\n     card_cap: 1000\\n     default_preset: plain\\n     presets: {plain: {temperature: 0.1}}\\n trace:\\n   mode: sizes\\n-  retain_days: 7\\n+  retain_days: 3\\n","errors":[],"restart":["none"],"warnings":[],"yaml":"# the hub's own comment\\nspace: hlibs\\nmemory: {url: \\"http://127.0.0.1:1\\", password_entry: MNEMO_NEO4J_PASSWORD}\\ndefault_profile: local\\nprofiles:\\n  local:\\n    url: \\"http://127.0.0.1:1\\"\\n    model: test-model\\n    request_size: 4096\\n    reserved_output: 512\\n    card_cap: 1000\\n    default_preset: plain\\n    presets: {plain: {temperature: 0.1}}\\ntrace:\\n  mode: sizes\\n  retain_days: 3\\n"}
"""


{-| `mnemo-library-proposals`: byte copy of poc-graphos
`mnemo/test/fixtures/console-api/library-proposals.json` (`library-refactor-proposals`, #141).
`GET /api/library-proposals`: the watched library `fixture-lib`, its dependent and one proposal.
-}
libraryProposalsJson : String
libraryProposalsJson =
    """{"counts":{"approved":0,"failed":0,"no-candidate":0,"proposed":1,"refused":0},"digest":"06f4fa4608638b1c0f5fa3d0a0a07b27","proposals":[{"branch":"use-fixture-lib-0-2-0-0-s1","candidates":[{"differences":"start-error texts","file":"mnemo/src/Mnemo/Infrastructure/Process.hs","replacement":"System.Process.Argv.run","risk":"medium","symbols":["runProgram"],"tests":["ProcessSpec"]}],"change":"use-fixture-lib-0-2-0-0","checked_at":"2026-12-29T00:00:00Z","decided_at":null,"decided_by":null,"dependent":"mnemo","dependent_repo":"jeremiepas/poc-graphos","failure":null,"id":"refactor-proposal-fixture-lib-0.2.0.0-for-mnemo","library":"fixture-lib","library_repo":"acme/fixture-lib","pull_request":"https://github.com/jeremiepas/poc-graphos/pull/200","reason":null,"release":{"commit":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","tag":"v0.2.0.0","url":"https://github.com/acme/fixture-lib/releases/tag/v0.2.0.0","version":"0.2.0.0"},"run":"refactor-proposal-fixture-lib-0.2.0.0","slices":"1,2","start_error":null,"start_output":null,"started_at":null,"status":"proposed","summary":"one piece","workflow":"dev-use-fixture-lib-0-2-0-0"}],"space":"poc","watched":[{"dependents":[{"name":"mnemo","overlaps":["Mnemo.Infrastructure.Process"],"path":"mnemo","repo":"jeremiepas/poc-graphos"}],"hackage":"fixture-lib","name":"fixture-lib","pin":"tag","repo":"acme/fixture-lib","since":null}]}
"""


{-| `mnemo-library-proposals`: byte copy of poc-graphos
`mnemo/test/fixtures/console-api/library-proposal-approved.json` (`library-refactor-proposals`, #141).
`POST /api/library-proposals/<id>/approve`, `200`: approved and started.
-}
libraryProposalApprovedJson : String
libraryProposalApprovedJson =
    """{"branch":"use-fixture-lib-0-2-0-0-s1","candidates":[{"differences":"start-error texts","file":"mnemo/src/Mnemo/Infrastructure/Process.hs","replacement":"System.Process.Argv.run","risk":"medium","symbols":["runProgram"],"tests":["ProcessSpec"]}],"change":"use-fixture-lib-0-2-0-0","checked_at":"2026-12-29T00:00:00Z","decided_at":"2026-12-29T00:00:00Z","decided_by":"ana","dependent":"mnemo","dependent_repo":"jeremiepas/poc-graphos","failure":null,"id":"refactor-proposal-fixture-lib-0.2.0.0-for-mnemo","library":"fixture-lib","library_repo":"acme/fixture-lib","pull_request":"https://github.com/jeremiepas/poc-graphos/pull/200","reason":null,"release":{"commit":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","tag":"v0.2.0.0","url":"https://github.com/acme/fixture-lib/releases/tag/v0.2.0.0","version":"0.2.0.0"},"run":"refactor-proposal-fixture-lib-0.2.0.0","slices":"1,2","start_error":null,"start_output":"started dev-use-fixture-lib-0-2-0-0","started_at":"2026-12-29T00:00:00Z","status":"approved","summary":"one piece","workflow":"dev-use-fixture-lib-0-2-0-0"}
"""


{-| `mnemo-library-proposals`: byte copy of poc-graphos
`mnemo/test/fixtures/console-api/library-proposal-decided.json` (`library-refactor-proposals`, #141).
The same `POST`, `409`: the proposal already decided.
-}
libraryProposalDecidedJson : String
libraryProposalDecidedJson =
    """{"error":"the proposal refactor-proposal-fixture-lib-0.2.0.0-for-mnemo is already approved by ana","proposal":{"branch":"use-fixture-lib-0-2-0-0-s1","candidates":[{"differences":"start-error texts","file":"mnemo/src/Mnemo/Infrastructure/Process.hs","replacement":"System.Process.Argv.run","risk":"medium","symbols":["runProgram"],"tests":["ProcessSpec"]}],"change":"use-fixture-lib-0-2-0-0","checked_at":"2026-12-29T00:00:00Z","decided_at":"2026-12-29T00:00:00Z","decided_by":"ana","dependent":"mnemo","dependent_repo":"jeremiepas/poc-graphos","failure":null,"id":"refactor-proposal-fixture-lib-0.2.0.0-for-mnemo","library":"fixture-lib","library_repo":"acme/fixture-lib","pull_request":"https://github.com/jeremiepas/poc-graphos/pull/200","reason":null,"release":{"commit":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","tag":"v0.2.0.0","url":"https://github.com/acme/fixture-lib/releases/tag/v0.2.0.0","version":"0.2.0.0"},"run":"refactor-proposal-fixture-lib-0.2.0.0","slices":"1,2","start_error":null,"start_output":"started dev-use-fixture-lib-0-2-0-0","started_at":"2026-12-29T00:00:00Z","status":"approved","summary":"one piece","workflow":"dev-use-fixture-lib-0-2-0-0"}}
"""


{-| `mnemo-library-proposals`: byte copy of poc-graphos
`mnemo/test/fixtures/console-api/library-proposal-refused.json` (`library-refactor-proposals`, #141).
`POST /api/library-proposals/<id>/refuse`, `200`: refused with who and why.
-}
libraryProposalRefusedJson : String
libraryProposalRefusedJson =
    """{"branch":"use-fixture-lib-0-2-0-0-s1","candidates":[{"differences":"start-error texts","file":"mnemo/src/Mnemo/Infrastructure/Process.hs","replacement":"System.Process.Argv.run","risk":"medium","symbols":["runProgram"],"tests":["ProcessSpec"]}],"change":"use-fixture-lib-0-2-0-0","checked_at":"2026-12-29T00:00:00Z","decided_at":"2026-12-29T00:00:00Z","decided_by":"ana","dependent":"mnemo","dependent_repo":"jeremiepas/poc-graphos","failure":null,"id":"refactor-proposal-fixture-lib-0.2.0.0-for-mnemo","library":"fixture-lib","library_repo":"acme/fixture-lib","pull_request":"https://github.com/jeremiepas/poc-graphos/pull/200","reason":"the differences matter","release":{"commit":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","tag":"v0.2.0.0","url":"https://github.com/acme/fixture-lib/releases/tag/v0.2.0.0","version":"0.2.0.0"},"run":"refactor-proposal-fixture-lib-0.2.0.0","slices":"1,2","start_error":null,"start_output":null,"started_at":null,"status":"refused","summary":"one piece","workflow":"dev-use-fixture-lib-0-2-0-0"}
"""


{-| `mnemo-library-proposals`: byte copy of poc-graphos
`mnemo/test/fixtures/console-api/approvals-library-proposals.json` (`library-refactor-proposals`, #141).
`GET /api/approvals` with one library proposal waiting.
-}
approvalsLibraryProposalsJson : String
approvalsLibraryProposalsJson =
    """{"approvals":[],"count":0,"digest":"13253e63bfbba0476180f27273f41cf0","issue_proposals":[],"library_proposals":[{"branch":"use-fixture-lib-0-2-0-0-s1","candidates":[{"differences":"start-error texts","file":"mnemo/src/Mnemo/Infrastructure/Process.hs","replacement":"System.Process.Argv.run","risk":"medium","symbols":["runProgram"],"tests":["ProcessSpec"]}],"change":"use-fixture-lib-0-2-0-0","checked_at":"2026-12-29T00:00:00Z","decided_at":null,"decided_by":null,"dependent":"mnemo","dependent_repo":"jeremiepas/poc-graphos","failure":null,"id":"refactor-proposal-fixture-lib-0.2.0.0-for-mnemo","library":"fixture-lib","library_repo":"acme/fixture-lib","pull_request":"https://github.com/jeremiepas/poc-graphos/pull/200","reason":null,"release":{"commit":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","tag":"v0.2.0.0","url":"https://github.com/acme/fixture-lib/releases/tag/v0.2.0.0","version":"0.2.0.0"},"run":"refactor-proposal-fixture-lib-0.2.0.0","slices":"1,2","space":"poc","start_error":null,"start_output":null,"started_at":null,"status":"proposed","summary":"one piece","workflow":"dev-use-fixture-lib-0-2-0-0"}],"spaces":[{"count":0,"error":null,"space":"poc"}]}
"""
