## Why

Approvals wait in three places (delivery gates, `approve*` steps of run threads, the dev gates
`approve-sN` and `approve-merge`), each read for one space, and none carries what a person needs to
decide: the pull request, the plan files, the evidence, the open points (graphos-studio #52). poc-graphos
#116 (`console-approvals`) added `GET /api/approvals`, one read across every served space with all of
it and the exact write that approves each item. The studio has no view of it.

## What Changes

- **A To approve entry** next to *Runs*, *Deliveries* and *Configuration* in the Mnemo page, with the
  number of pending approvals in its label, read on every poll so it shows whichever view is open.
- **One card per approval**, oldest first: title, space, kind (run step or delivery gate), since when it
  waits, what approving lets go, the pull requests with state, CI and mergeability, the plan files as
  GitHub links at the pull request head, the evidence, the open points (tasks, tasks left to a person,
  checks), and the console paths of the run, its graph and the step-run log.
- **Missing facts are muted with their reason** (`unavailable.<field>`), never shown as "none".
- **Approve** performs exactly the `approve` descriptor of the item: the form or JSON body, the
  `Accept` header and the session's `X-CSRF-Token`, with the shared *Your name* field; when the item
  carries `select_space` the studio selects that space first and puts the session's space back
  afterwards. The control is disabled with the console's own reason when `available` is false. A
  `409` closes the card's control with who gave it first; any other refusal is shown inline. The list
  is read again after every write, and an item is never shown as approved before the console answered.
- **No refuse control**: the console has no refuse route (`refuse` is `null` with its reason), so the
  card says refusing is not available. The generated `summary` is `null` today; when present it is
  shown marked as generated.
- **A space that could not be read** shows its error; the other spaces' approvals stay. A console
  without the route (`404`) is shown as not offering approvals yet.

## Capabilities

### New Capabilities

- `mnemo-to-approve`: the To approve view of the Mnemo page.

### Modified Capabilities

None.

## Impact

- New `Mnemo.ApprovalData` (shapes, decoder, request building), `Mnemo.Approvals` (state),
  `Mnemo.ApprovalsView`; `Mnemo.Api` (`getApprovals`, `sendApproval`), `Mnemo.State`, `Mnemo.RunList`,
  `Mnemo.App`, `Tokens` (card rules).
- A byte copy of poc-graphos `approvals.json` under `tests/Mnemo/fixtures/console-approvals/`, embedded
  in `Fixtures.elm` and listed in `.scripts/fixture-drift-check.sh`.
- Needs a console built from poc-graphos #116 or later; an older one answers `404` and the page says so.
