module Mnemo.Fixtures exposing
    ( graphJson
    , transcriptJson
    , transcriptLiveJson
    , transcriptNoneJson
    , orchestratorsJson
    , orchestratorsRealJson
    , orchestratorsThreeCasesJson
    , orchestratorsOneBadItemJson
    , writeStartJson
    , writeStopJson
    , writeBeatRefusedJson
    , inboxJson
    , orchestratorGoneJson
    , orchestratorLiveJson
    , orchestratorNeverJson
    , orchestratorWordsJson
    , proposalJson
    , runJson
    , runNoTokensJson
    , runsJson
    , runsMalformedJson
    , runsNoTokensJson
    , runsWithParamsJson
    , sessionJson
    , sessionMnemoJson
    , startBusyJson
    , startJson
    , startLaunchFailedJson
    , startLiveRunJson
    , startMalformedJson
    , startNoCsrfJson
    , startNotImportedJson
    , startNotStartableJson
    , startParameterMissingJson
    , stepRunJson
    , stepRunProposalJson
    , workflowsJson
    , deliveriesJson
    , deliveryJson
    , deliveryApproveJson
    , deliveryApproveGivenJson
    , deliveryApproveUnknownJson
    , controlRerunJson
    , controlCancelJson
    , controlResumeJson
    , runHeldJson
    , runGraphJson
    , stepRunTraceJson
    , stepRunTraceSizesJson
    , stepRunLinksJson
    , deliveryPendingJson
    , spacesJson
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
    """{"error":"the body must be a JSON object with exactly workflow (text), params (an object of text values) and by (text)"}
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
