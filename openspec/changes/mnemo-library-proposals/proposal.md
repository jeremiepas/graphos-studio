## Why

Parts of mnemo are being rewritten as standalone Haskell libraries. Each time one of them publishes a release
that replaces code a project still has its own copy of, someone has to notice it and plan the refactoring by hand.
jeremiepas/graphos-studio#55 asks that mnemo propose that refactoring, and that a person see the proposal in the
Backlog and in To approve and start it or dismiss it with a reason.

The backend is merged: poc-graphos #141 (`library-refactor-proposals`, console API v6) watches the libraries a
space declares, analyses each new release against every dependent, generates the OpenSpec change
`use-<lib>-<version>`, its `dev-<change>` workflow and a draft pull request, and records a proposal. It serves
`GET /api/library-proposals` and `GET /api/library-proposals/<id>`, takes `POST /api/library-proposals/<id>/approve`
and `/refuse` (CSRF), and adds a `library_proposals` member to `GET /api/approvals`. Approving starts the dev
workflow; refusing records who and why, and that version is never proposed again. This change is the studio side.

## What Changes

- **Move the Mnemo pin** in `dev-stack/pins.json` to poc-graphos `dad4ec2` (console API v6), record its manifest
  as `dev-stack/console-api-manifest.json`, re-copy the fixtures it changed, and set
  `Mnemo.Decode.expectedApiVersion` to 6.
- **The Backlog gains a "Library refactorings" block** for the selected space: the watched libraries with their
  dependents and the count per status, then every proposal, the waiting ones first. It is absent when the console
  does not serve the route or the space watches nothing, and says so in one muted line when the read failed.
- **A proposal card** names the library, the release (linked to its GitHub release page), the dependent, the
  generated summary, the candidates (file, symbols, what replaces them, the differences, the risk, the covering
  tests), and what was generated: the OpenSpec change, the dev workflow, the slices, the branch and the draft pull
  request. A decided card says who approved it and that the workflow started, who refused it and why, that the
  check failed, or that the analysis found no candidate.
- **Approve…** opens a form that names the workflow it starts and asks for the person's name; **Approve and start**
  sends the approval. **Refuse…** asks for a name and a reason. An approval whose start failed (`502`) stays
  waiting, says why, and offers **Retry the start…**, which approves again (the console retries only the start).
- **The To approve page lists the `library_proposals`** still waiting in every served space, with the same cards
  and actions. They are not added to the approvals count.
- **An abandoned run** (console API v5, `run-abandoned`, included by the pin move) shows a header block naming the
  attempts its holder left running and the ones not counted, with **Resume** and the matching
  `mnemo run --resume` command.
- **Fixtures from mnemo**: the five `library-refactor-proposals` files are byte copies in
  `tests/Mnemo/fixtures/console-library-proposals/`, checked against the manifest.

Not in this change: editing the watched libraries (the configuration editor already edits the space's
configuration), running `mnemo library check` from the studio, and the trigger from a merged OpenSpec change of a
library (not served by the console yet).

## Capabilities

### New Capabilities

- `mnemo-library-proposals`: showing, approving and refusing the refactorings mnemo proposes when a watched
  library is released.

### Modified Capabilities

## Impact

`Mnemo.LibraryData` (shapes, decoders, outcomes, bodies), `Mnemo.LibraryProposals` (state and update),
`Mnemo.LibraryProposalsView`, `Mnemo.Api` (one read, two writes), `Mnemo.ApprovalData` (`libraryProposals`),
`Mnemo.BacklogView`, `Mnemo.ApprovalsView`, `Mnemo.GraphView` (the abandoned block), `Mnemo.State` (`libraries`,
`LibraryMsg`, `ResumeAbandoned`), `Studio.DesignSystem.Tokens` (the candidates table), the pin and the fixtures.
