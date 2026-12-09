module Mnemo.Fixtures exposing
    ( graphJson
    , orchestratorsLiveAndDeadJson
    , orchestratorsNoneConfiguredJson
    , writeStartSuccessJson
    , writeStopSuccessJson
    , writeBeatSuccessJson
    , writeUnauthorizedJson
    , writeForbiddenJson
    , writeConflictJson
    , writeUnprocessableJson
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


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/orchestrators-list/live-and-dead.json`.
-}
orchestratorsLiveAndDeadJson : String
orchestratorsLiveAndDeadJson =
    """
{
  "digest": "a1b2c3d4",
  "orchestrators": [
    {
      "name": "console",
      "space": "console",
      "directory": "/home/console/workspace/console",
      "live": true,
      "pid": 4242,
      "host": "console.local",
      "last_heartbeat": "2026-11-26T22:25:08Z",
      "sequence": 3,
      "held": 2,
      "launched": 1,
      "left_to_person": 4,
      "causes": ["decided", "granted"],
      "restarts": 0,
      "last_exit": null,
      "log": "/xdg-state/mnemo/orchestrator/console/console.log",
      "workflows": ["dev-plan", "release"],
      "controls": { "start": false, "stop": true, "beat": true },
      "holding": [
        {
          "run": "run|console|r1",
          "workflow": "dev-plan",
          "space": "console",
          "pid": 4300,
          "host": "console.local",
          "since": "2026-11-26T22:20:00Z",
          "what": "the cause decided moves it"
        },
        {
          "run": "run|graphos-studio|r2",
          "workflow": "build",
          "space": "graphos-studio",
          "pid": 4301,
          "host": "console.local",
          "since": "2026-11-26T22:10:00Z",
          "what": "the next heartbeat launches it"
        }
      ]
    },
    {
      "name": "graphos-studio",
      "space": "graphos-studio",
      "directory": "/home/console/workspace/graphos-studio",
      "live": false,
      "pid": null,
      "host": null,
      "last_heartbeat": "2026-11-26T10:00:00Z",
      "sequence": 12,
      "held": 0,
      "launched": 5,
      "left_to_person": 0,
      "causes": [],
      "restarts": 1,
      "last_exit": "2026-11-26T21:00:00Z",
      "log": "/xdg-state/mnemo/orchestrator/graphos-studio/graphos-studio.log",
      "workflows": ["build"],
      "controls": { "start": true, "stop": false, "beat": false },
      "holding": []
    }
  ]
}
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/orchestrators-list/none-configured.json`.
-}
orchestratorsNoneConfiguredJson : String
orchestratorsNoneConfiguredJson =
    """
{
  "digest": "00000000",
  "orchestrators": []
}
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/writes/start-success.json`.
-}
writeStartSuccessJson : String
writeStartSuccessJson =
    """
{
  "digest": "b2c3d4e5",
  "recorded": "The graphos-studio orchestrator is now live",
  "orchestrator": {
    "name": "graphos-studio",
    "space": "graphos-studio",
    "directory": "/home/console/workspace/graphos-studio",
    "live": true,
    "pid": 4242,
    "host": "console.local",
    "last_heartbeat": "2026-11-26T22:26:08Z",
    "sequence": 13,
    "held": 0,
    "launched": 6,
    "left_to_person": 0,
    "causes": [],
    "restarts": 1,
    "last_exit": null,
    "log": "/xdg-state/mnemo/orchestrator/graphos-studio/graphos-studio.log",
    "workflows": ["build"],
    "controls": { "start": false, "stop": true, "beat": true },
    "holding": []
  }
}
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/writes/stop-success.json`.
-}
writeStopSuccessJson : String
writeStopSuccessJson =
    """
{
  "digest": "c3d4e5f6",
  "recorded": "The console orchestrator is stopped",
  "orchestrator": {
    "name": "console",
    "space": "console",
    "directory": "/home/console/workspace/console",
    "live": false,
    "pid": null,
    "host": null,
    "last_heartbeat": "2026-11-26T22:25:08Z",
    "sequence": 3,
    "held": 0,
    "launched": 1,
    "left_to_person": 4,
    "causes": ["decided", "granted"],
    "restarts": 0,
    "last_exit": "2026-11-26T22:25:08Z",
    "log": "/xdg-state/mnemo/orchestrator/console/console.log",
    "workflows": ["dev-plan", "release"],
    "controls": { "start": true, "stop": false, "beat": false },
    "holding": []
  }
}
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/writes/beat-success.json`.
-}
writeBeatSuccessJson : String
writeBeatSuccessJson =
    """
{
  "digest": "d4e5f6a7",
  "recorded": "A beat is recorded for the console orchestrator",
  "orchestrator": {
    "name": "console",
    "space": "console",
    "directory": "/home/console/workspace/console",
    "live": true,
    "pid": 4242,
    "host": "console.local",
    "last_heartbeat": "2026-11-26T22:27:08Z",
    "sequence": 4,
    "held": 2,
    "launched": 1,
    "left_to_person": 4,
    "causes": ["decided", "granted"],
    "restarts": 0,
    "last_exit": null,
    "log": "/xdg-state/mnemo/orchestrator/console/console.log",
    "workflows": ["dev-plan", "release"],
    "controls": { "start": false, "stop": true, "beat": true },
    "holding": [
      {
        "run": "run|console|r1",
        "workflow": "dev-plan",
        "space": "console",
        "pid": 4300,
        "host": "console.local",
        "since": "2026-11-26T22:20:00Z",
        "what": "the cause decided moves it"
      }
    ]
  }
}
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/writes/unauthorized.json`.
-}
writeUnauthorizedJson : String
writeUnauthorizedJson =
    """
{ "error": "unauthorized", "decision": "the session expired" }
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/writes/forbidden.json`.
-}
writeForbiddenJson : String
writeForbiddenJson =
    """
{ "error": "forbidden", "decision": "the console refuses to stop this orchestrator" }
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/writes/conflict.json`.
-}
writeConflictJson : String
writeConflictJson =
    """
{ "error": "conflict", "decision": "the orchestrator is already running" }
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/writes/unprocessable.json`.
-}
writeUnprocessableJson : String
writeUnprocessableJson =
    """
{ "error": "unprocessable", "decision": "there is no run to start on this orchestrator" }
"""


proposalJson : String
proposalJson =
    """{"capabilities":{"modified":[],"new":["fixture-summary"]},"change":"fixture-change","digest":"bc8284f17ba588648dac4b7414da1faf","paths":{"proposal":"openspec/changes/fixture-change/proposal.md","tasks":"openspec/changes/fixture-change/tasks.md"},"run":"run|poc|r1","source":"changes","summary":"Adds the proposal route","tasks":{"done":2,"open":3},"what_changes":["**A summary of a change, from its files.** A pure function turns the text of `proposal.md` into\\n  `why` and `what_changes`.\\n  - A sub-bullet stays with its bullet.","**One route.** `GET /api/runs/RUN/proposal` answers the summary."],"why":"A person at an approval gate cannot see what a run proposes without opening files."}
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/deliveries.json`:
four deliveries, at a human `s10`, at `wt` with `w3` pending, never synced, and
done. Written from the contract of `console-delivery` until that change is
merged in `poc-graphos`.
-}
deliveriesJson : String
deliveriesJson =
    """
{
  "deliveries": [
    {
      "workflow": "SOL-2062",
      "linear": "In Progress",
      "current": "s10",
      "model": "human",
      "done": 10,
      "total": 14,
      "prs": [
        "org/repo#98 OPEN"
      ],
      "blockers": [
        "human only"
      ],
      "approvals": [
        {
          "id": "w3",
          "label": "W.3. Approbation",
          "gates": "s10",
          "given": {
            "by": "Jeremie",
            "at": "2026-12-01T10:07:23Z"
          }
        }
      ]
    },
    {
      "workflow": "SOL-2",
      "linear": "In Progress",
      "current": "wt",
      "model": "claude-sonnet-4",
      "done": 3,
      "total": 19,
      "prs": [
        "org/repo#12 OPEN"
      ],
      "blockers": [
        "the pull request #14 has a failed check"
      ],
      "approvals": [
        {
          "id": "w3",
          "label": "W.3. Approbation",
          "gates": "wt",
          "given": null
        }
      ]
    },
    {
      "workflow": "SOL-4",
      "linear": null,
      "current": "s2",
      "model": null,
      "done": 1,
      "total": 19,
      "prs": [],
      "blockers": [],
      "approvals": [
        {
          "id": "w3",
          "label": "W.3. Approbation",
          "gates": "wt",
          "given": null
        }
      ]
    },
    {
      "workflow": "SOL-3",
      "linear": "Done",
      "current": null,
      "model": null,
      "done": 19,
      "total": 19,
      "prs": [],
      "blockers": [],
      "approvals": []
    }
  ],
  "digest": "d1e1f0a2"
}
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/delivery.json`: the
board of `SOL-2062`, current step `s10` and human, `w3` given by `Jeremie` at
10:07.
-}
deliveryJson : String
deliveryJson =
    """
{
  "workflow": "SOL-2062",
  "current": "s10",
  "blockers": [
    "human only"
  ],
  "steps": [
    {
      "id": "s0",
      "title": "Fetch the Linear issue",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s1",
      "title": "Dossier index",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s2",
      "title": "plan.md",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s3",
      "title": "Impact graph",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s4",
      "title": "Sub-tasks",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s5",
      "title": "OpenSpec change",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s6",
      "title": "Code and tests",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s7",
      "title": "Open the pull request",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s8",
      "title": "Review and CI loop",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s9",
      "title": "Ready to merge",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s10",
      "title": "Human merges",
      "state": "waiting",
      "gate": false,
      "current": true
    },
    {
      "id": "pf",
      "title": "Proofs after the merge",
      "state": "todo",
      "gate": false,
      "current": false
    },
    {
      "id": "ld",
      "title": "Linear Done",
      "state": "todo",
      "gate": false,
      "current": false
    },
    {
      "id": "cl",
      "title": "Worktree and branch removed",
      "state": "todo",
      "gate": false,
      "current": false
    }
  ],
  "approvals": [
    {
      "id": "w3",
      "label": "W.3. Approbation",
      "gates": "s10",
      "given": {
        "by": "Jeremie",
        "at": "2026-12-01T10:07:23Z"
      },
      "reached": true
    }
  ],
  "events": [
    {
      "step": "s10",
      "kind": "approve",
      "summary": "w3",
      "by": "Jeremie",
      "at": "2026-12-01T10:07:23Z"
    }
  ],
  "digest": "b4a7c210"
}
"""


{-| Provisional fixture `tests/Mnemo/fixtures/provisional/delivery-approve.json`:
the board a `200` answers, at `wt` with `w3` given by `ana`.
-}
deliveryApproveJson : String
deliveryApproveJson =
    """
{
  "workflow": "SOL-2",
  "current": "wt",
  "blockers": [],
  "steps": [
    {
      "id": "s0",
      "title": "Fetch the Linear issue",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s1",
      "title": "Dossier index",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "s2",
      "title": "plan.md",
      "state": "done",
      "gate": false,
      "current": false
    },
    {
      "id": "wt",
      "title": "Worktree",
      "state": "running",
      "gate": false,
      "current": true
    },
    {
      "id": "lc",
      "title": "Linear comment and In Progress",
      "state": "todo",
      "gate": false,
      "current": false
    },
    {
      "id": "s6",
      "title": "Code and tests",
      "state": "todo",
      "gate": false,
      "current": false
    }
  ],
  "approvals": [
    {
      "id": "w3",
      "label": "W.3. Approbation",
      "gates": "wt",
      "given": {
        "by": "ana",
        "at": "2026-12-01T10:12:00Z"
      },
      "reached": true
    }
  ],
  "events": [
    {
      "step": "wt",
      "kind": "approve",
      "summary": "w3",
      "by": "ana",
      "at": "2026-12-01T10:12:00Z"
    }
  ],
  "digest": "c05be1f7"
}
"""


{-| Provisional fixture
`tests/Mnemo/fixtures/provisional/delivery-approve-given.json`: the `409` of an
approval someone gave first.
-}
deliveryApproveGivenJson : String
deliveryApproveGivenJson =
    """
{
  "error": "the approval w3 is already given by Jeremie at 2026-12-01T10:07:23Z",
  "by": "Jeremie",
  "at": "2026-12-01T10:07:23Z"
}
"""


{-| Provisional fixture
`tests/Mnemo/fixtures/provisional/delivery-approve-unknown.json`: the `404` of
an approval the catalogue does not declare, naming the declared approvals.
-}
deliveryApproveUnknownJson : String
deliveryApproveUnknownJson =
    """
{
  "error": "the catalogue declares only w3",
  "approvals": ["w3"]
}
"""
