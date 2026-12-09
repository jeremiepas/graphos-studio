## Why

A run of the console can work on an OpenSpec proposal, and a gate of that run such as
`accept-proposal` asks a person to validate that proposal before the run goes on. Today, to
validate it, a person leaves the runs and opens the proposal's files somewhere, instead of
deciding beside the run.

- **The Mnemo page shows the run, not its proposal.** `mnemo-workbench` lists the runs and draws
  the graph of one, and `mnemo-decisions` shows what waits at a gate, but neither says what the
  proposal of a run is. A person who has to judge `accept-proposal` reads the proposal from files,
  not from the page where the run is.
- **A gate waits for a decision the page can support.** When a run waits at an accept-proposal
  gate, the page already goes to that run. Showing the proposal there is the first thing a person
  needs to approve or refuse it, and it is read-only, like the rest of the page.
- **The route for the proposal exists as a plan, not yet.** The companion change
  `run-proposal-summary` in `poc-graphos` adds `GET /api/runs/<run>/proposal` with the summary of
  the change a run works on. It is not applied yet, so the page is built and tested against a
  fixture of it, as `mnemo-decisions` was against `console-api`.

**The hypothesis, not a result:** a person who sees the proposal summary on the page, where the
run is, validates a gate such as `accept-proposal` sooner and opens fewer files. This is not
measured today.

## What Changes

- **A proposal section in the run view.** For a run the console's `GET /api/runs/<run>/proposal`
  gives a proposal for, the Mnemo page shows a proposal section: the summary sentence, the Why
  text, the What Changes as bullets, the new capabilities, the modified capabilities, the task
  counts (done, open), and the source path of the proposal, shown as the console gave them.
- **The proposal section at an accept-proposal gate.** When a run waits at an accept-proposal
  gate, the same proposal section is shown at the gate, so a person validates the proposal before
  approving the run, without opening its files.
- **A run without a change shows nothing.** A run that works on no proposal is answered `404`;
  the page shows no proposal section for it.
- **A missing or unreadable proposal shows the error.** When the proposal is missing or the
  answer does not decode, the page shows the console's error in place of the proposal section,
  as the graph view shows an error for a run whose graph route fails.
- **A read-only section.** The section reads the proposal and writes nothing. The approve action
  of a gate stays with `mnemo-decisions` and `mnemo-run-controls`; this section only shows what a
  proposal is.

Not in this change: the approve, refuse and other writes of a gate (they stay with
`mnemo-decisions` / `mnemo-run-controls`); the content of a proposal, which the proposal of the
run's change defines; the `poc-graphos` route itself, which `run-proposal-summary` adds.

## Capabilities

### New Capabilities

- `mnemo-proposal-summary`: the proposal section of the Mnemo page, shown in the run view and at
  an accept-proposal gate, read from `GET /api/runs/<run>/proposal`: the summary sentence, the Why,
  the What Changes, the new and modified capabilities, the task counts and the source path, and
  how the page shows no proposal and an error.

### Modified Capabilities

None. The section only reads, so the rule of `mnemo-workbench` that the page writes nothing but
the space selection holds unchanged.

## Impact

- **Code**: `src/Mnemo/**` (a module for the proposal section and its data; `Api.elm`, `Decode.elm`
  and `App.elm` gain the read of the proposal and the section), `tests/Mnemo/**` (a fixture of the
  proposal and its tests), `README.md` (the section and what it reads). No new Elm dependency is
  expected.
- **Depends on `poc-graphos`** for `GET /api/runs/<run>/proposal`, in the change `run-proposal-summary`.
  The section is built and tested against a fixture copied byte for byte from `poc-graphos`
  `origin/main` `mnemo/test/fixtures/console-api` once `run-proposal-summary` is merged, and its
  live check waits for that merge and for the Mnemo pin of the dev stack to move.
- **Security.** The section writes nothing and carries no credential. It shows the proposal of a
  run so a person can read it; it never lets a person approve, refuse or change a proposal.
- No new store, port or origin. The graph Studio is not changed.
