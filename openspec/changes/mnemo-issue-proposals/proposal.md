## Why

While an agent implements a task it finds problems that belong to another repository: a library that does not
build on the compiler of the run, a function a dependency should export, a follow-up for a consumer. Today the
finding stays in a step log. jeremiepas/graphos-studio#56 asks that such a proposal be shown on the step, in the
run thread and in To approve, and that a person create the issue (with their name) or discard it (with a reason).

The backend is merged: poc-graphos #131 (`issue-proposals`, console API v3) records the proposals, serves
`GET /api/issue-proposals`, `GET /api/issue-proposals/<id>`, `GET /api/issue-proposals/<id>/similar` and
`GET /api/step-runs/<key>/issue-proposals`, takes `POST /api/issue-proposals/<id>/create` and `/discard` (CSRF), and
adds an `issue_proposals` member to `GET /api/approvals`. The studio pins it in `mnemo-pin-v3`; this change is the
studio side. An agent never creates an issue: only a person pressing a button here does.

## What Changes

- **The node inspector gains a "Proposed issues" section** for the shown step run: per proposal the repository,
  the title, the body folded, the labels, the evidence and the status. It says nothing when the step run has
  none, and a muted line when the read failed or the console does not serve the route.
- **Create** opens a form that first reads the similar open issues of the target repository
  (`GET .../similar`) and lists them, then asks for the person's name. When similar issues exist (or the read
  failed) the button says **Create anyway** and only that request carries `acknowledge_similar: true`; a `409`
  with similar issues puts the form in the same state and creates nothing. **Discard** asks a name and a reason.
- **A created proposal links its issue** in a new tab (`rel="noopener noreferrer"`), only when the address
  starts with `https://github.com/`; any other address is text.
- **The To approve page lists the `issue_proposals`** still proposed in every served space, with the same cards and
  actions. They are not added to the approvals count.
- **Fixtures from mnemo**: the eight files of `issue-proposals` are byte copies in
  `tests/Mnemo/fixtures/console-issue-proposals/`, checked by `.scripts/fixture-drift-check.sh` (and, with a
  poc-graphos checkout, `.scripts/mnemo-fixture-check.sh`).

Not in this change: the run thread (`Thread.elm` lists the step run's own messages; the section is in the node
inspector that opens from it), the allowlist editor (the configuration editor already edits `issues.targets`),
`create-auto`, and a step that waits for an issue to close.

## Capabilities

### New Capabilities

- `mnemo-issue-proposals`: showing, creating and discarding the issues agents propose.

### Modified Capabilities

## Impact

`Mnemo.IssueData` (shapes, decoders, outcomes, bodies), `Mnemo.IssueProposals` (state and update),
`Mnemo.IssueProposalsView`, `Mnemo.Api` (two reads, two writes), `Mnemo.ApprovalData` (`issueProposals`),
`Mnemo.NodeView`, `Mnemo.ApprovalsView`, `Mnemo.State` (`issues`, `IssueMsg`).

Stacked on `mnemo-pin-v3`: it needs the console API v3 fixtures and the pin of that change.
