module Mnemo.DeliveryScenarios exposing
    ( deliveriesScenarioJson
    , deliveryHumanStepJson
    )

{-| Scenario data for the rules of the Deliveries view, written by hand. These
are NOT contract fixtures: no file under `tests/Mnemo/fixtures/` holds them and
`.scripts/fixture-drift-check.sh` does not check them. The contract fixtures,
copied from the console, are in `Mnemo.Fixtures`; their samples are too small
to exercise every rule (two deliveries, no human step, never a synced or a done
delivery), so the tests of the waiting rule, the row order, the filter counts and
the board of a human step read these values. They keep the field names of the
emitted files, so the same decoders read them.
-}


{-| Four deliveries, one per case of the view's rules: `SOL-2062` at a human
`s10`, `SOL-2` at `wt` with `w3` pending (both wait for a person), `SOL-4`
never synced with `w3` gating a later step (moving), and `SOL-3` done.
-}
deliveriesScenarioJson : String
deliveriesScenarioJson =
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


{-| The board of `SOL-2062`: fourteen steps, current step `s10` waiting for a
person, its `human only` blocker, and `w3` given by `Jeremie` at 10:07.
-}
deliveryHumanStepJson : String
deliveryHumanStepJson =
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
