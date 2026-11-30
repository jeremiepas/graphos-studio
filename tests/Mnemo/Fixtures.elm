module Mnemo.Fixtures exposing
    ( graphJson
    , inboxJson
    , orchestratorGoneJson
    , orchestratorLiveJson
    , orchestratorNeverJson
    , orchestratorWordsJson
    , runJson
    , runNoTokensJson
    , runsJson
    , runsMalformedJson
    , runsNoTokensJson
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

