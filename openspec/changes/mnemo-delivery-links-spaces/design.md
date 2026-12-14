## Context

The console of poc-graphos #70 serves `pull_requests` (with `url`), the board's `done`, `total`,
`changes` and the events' `evidence` and `pr`, and `GET /api/spaces`. The pinned console (`11a0709`)
serves none of them. Another branch is changing the run thread and run list at the same time, so this
change keeps its edits to those modules small.

## Goals / Non-Goals

**Goals:** link pull requests without guessing; draw a summary before any Approve control; list
every space read-only.

**Non-Goals:** selecting or serving a space that is not in `console.spaces`; new console writes;
moving the console pin, which is done after #70 merges.

## Decisions

1. **Optional decoding of the new fields.** `pull_requests`, `done`, `total`, `changes`,
   `evidence` and `pr` decode with defaults, so the pinned console's merged fixtures still decode.
   An absent field is shown as "not available", or as the `prs` text.
2. **Links only from the console's `url`.** `Summary.pullRequestLink` accepts an `http(s)` URL and
   nothing else. There is no fallback that builds a URL. This guards against `javascript:` URLs and
   follows #22's rule against guessing a repository.
3. **The row is a group.** A `<button>` cannot hold a link. The row becomes a `div` with a select
   button, then the pull-request line, the blockers and the approvals. `aria-current` stays on the
   button.
4. **The summary and the control are one block.** `viewDeliveryApproveControl` and the thread's
   approval branch draw `Summary.viewSummary` first, so no Approve control is drawn without it.
   "more" is a native `<details>`, with no state in the model.
5. **Spaces state in its own module.** `Mnemo.Spaces` holds the state, the join with the session,
   and the counts text. `State` adds one field and one message, and reads the list with the session
   and after a selection.

## Risks / Trade-offs

- The provisional fixtures drift from the merged ones until #70 merges →
  `.scripts/mnemo-fixture-check.sh` names them as provisional, and their byte comparison follows the
  source named in its third column.
- The summary in the thread lacks step titles and pull requests, which a run does not carry → it
  says "not available".
