## Context

See `proposal.md`, Why. What shapes the design:

- **The view of a run that exists.** The graph view of a run (`mnemo-workbench`) fetches
  `/api/runs/<run>/graph` once for the selected run and `/api/runs/<run>` on every poll, and draws
  it read-only in `src/Mnemo/App.elm`, with the decoders in `src/Mnemo/Decode.elm` and the reads
  in `src/Mnemo/Api.elm`. The proposal section is one more read-only section of that run view,
  beside the graph.
- **The route for the proposal.** The companion change `run-proposal-summary` in `poc-graphos`
  adds `GET /api/runs/<run>/proposal`, answered for a run that works on an OpenSpec change and
  answered `404` for a run that works on none. The shape of a proposal (summary sentence, Why, What
  Changes, new and modified capabilities, task counts, source path) is fixed by that change, not by
  this one.
- **The gate that shows it.** When a run waits at an accept-proposal gate, the page already goes to
  that run. The proposal section is shown there the same way it is shown in the run view, so a
  person validates the proposal before deciding about the gate.
- **What a read-only view does not touch.** The approve, refuse and other writes of a gate stay
  with `mnemo-decisions` / `mnemo-run-controls`. This section reads the proposal and writes nothing.
- **How `mnemo-decisions` and `mnemo-orchestrator-view` did it.** Both were built and tested
  against fixtures of unapplied changes, and both hide the view or an error when the route is not
  served. The proposal section follows them: built against a fixture, and live-checked after the
  change is applied.

## Goals / Non-Goals

**Goals:**

- A person reads the proposal summary beside the run it is about, at the run view and at an
  accept-proposal gate, without opening the proposal's files.
- The page shows no proposal for a run that works on none, and the console's error for a proposal
  it cannot read, exactly as the graph view shows an error for a run whose graph route fails.
- The section is read-only: it posts no write and carries no credential.

**Non-Goals:**

- Any write of a gate: approve, refuse, resume or the other actions of `mnemo-decisions` /
  `mnemo-run-controls`.
- The content of a proposal or the `poc-graphos` route that serves it.
- The `404` of a run without a change: it shows nothing, not a "no proposal" message.
- A second entry, a panel, or a poll of the proposal on every run.

## Decisions

### 1. One section of the run view, not a new entry

The proposal section is a part of `src/Mnemo/App.elm`, shown beside the graph of the selected run
and at an accept-proposal gate, with the same session, the same space and the same poll.

| Alternative | Why not |
|---|---|
| A separate entry (`public/proposal/`) | A second copy of the session and space handling, and no run to show it against. |
| A full-page proposal view | It would separate the proposal from the run and the gate it is about. |

### 2. Read the proposal once per run, like the graph

`/api/runs/<run>/proposal` is fetched once when the run is selected, stored in the model, and
refreshed while the section is open at the interval `/api/session.poll` names. A run selected
again re-reads it.

| Alternative | Why not |
|---|---|
| Poll the proposal on every run | One extra request per run every poll, for a thing that changes only when the run's gate changes. |
| Fetch it only at the gate | The section is also the first thing a person reads in the run view, before the gate. |

### 3. `404` shows nothing, another error shows the console's message

The page maps the answer of `/api/runs/<run>/proposal` to three states: a proposal is shown as
given; a `404` shows no section at all; any other failure (`401`, or a body that does not decode)
shows the console's error in place of the section. This mirrors the graph view, which shows an
error for a run whose graph route fails.

| Alternative | Why not |
|---|---|
| Treat a `404` as an empty proposal and show a "nothing to approve" message | The proposal of a run without a change is nothing to read; showing a message would be a section the idea does not want. |
| Show a partial section when part of the answer decodes | The page shows the whole proposal or the whole error; a half-built section would mislead a validator. |

### 4. Decoders against a byte-for-byte fixture, and a live check after

The decoder of `/api/runs/<run>/proposal` is tested against a fixture copied byte for byte from
`poc-graphos` `origin/main` `mnemo/test/fixtures/console-api`, once `run-proposal-summary` is
merged. Before that merge the fixture is absent, so the decoder tests are written and held, and
the live check copies the real fixture in and re-runs them, recording any difference of shape.

| Alternative | Why not |
|---|---|
| Write the fixture here from the contract's text | The decoder could pass its own shape and fail on the real console; byte for byte avoids that, as the idea requires. |
| Build the section after the API exists | The wait would only move the work; the section is built and tested against the fixture, as the other read-only views were. |

### 5. The contents are shown as given, not re-parsed

The proposal is shown as the console gave it: the summary sentence, the Why text, the What Changes
bullets, the new and modified capabilities, the task counts and the source path. The page parses
only enough to place each part, and renders the texts as they are. The source path is shown as a
copyable text; the page does not open it.

| Alternative | Why not |
|---|---|
| Parse the proposal into the page's own model | A second model would drift from the console's, and the page adds nothing to the proposal's meaning. |
| Link the source path to read it | Reading a file is a write of a different kind; the section reads only the proposal. |

## Risks / Trade-offs

- [The real shape differs from the byte-for-byte fixture] → The live check copies the real fixture
  in once `run-proposal-summary` is merged and re-runs the decoder tests, recording each difference
  and the decoder change it needed.
- [The proposal content is long] → The section wraps and scrolls; it shows the texts as the
  console cut them and adds no cut of its own.
- [The route is not served yet] → The section is built against a fixture; the live check waits for
  the merge and for the Mnemo pin of the dev stack to move. Until then a `404` shows nothing.
- [A partial answer] → A body that does not hold a decodable proposal shows the whole error, not a
  half-built section.
- [A validator expects an empty message for a run without a change] → The idea says a `404` shows
  nothing; the page shows no section and no "nothing to approve" notice.

## Migration Plan

The section is additive. It is merged with its tests against the byte-for-byte fixture; the live
check runs after `run-proposal-summary` is applied in `poc-graphos`, the Mnemo pin of the dev stack
moves, and the real fixture replaces the held one. Rollback is a revert of the merge: the page
writes nothing the console does not record itself.

## Open Questions

- Should the proposal section also appear in the run list, next to a run that is about to be
  approved? Left out here: it is shown in the run view and at the gate; a list entry would repeat
  it.
