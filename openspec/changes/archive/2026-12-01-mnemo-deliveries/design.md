## Context

The Mnemo page (`src/Mnemo/**`, built to `public/mnemo/mnemo.js`, served by `mnemo web
--frontend-dir` at `/studio/`) has three columns: the spaces, the list column (`RunList.viewRuns`:
the note, the orchestrator, the heartbeats, the new-proposal panel, the run filter, the run
groups) and the detail column (the run graph and its node). One poll (`State.Poll`) reads the runs
and the panels of the selected space.

Mnemo keeps two kinds of work in a space: runs (`mnemo run`, served by `/api/runs`) and delivery
workflows (`mnemo delivery`, one per Linear issue, events written by `record`, `backfill`,
`approve`). The console serves the second kind only as text entries of `/api/attention`. Measured
on 2026-12-01 in the `solario` space: 1 run, 32 delivery workflows (12 done, 8 at `s10`), 8
delivery entries in the attention list.

`console-delivery` (in `poc-graphos`, proposed on 2026-12-01 on branch `console-delivery-s1`, not
merged) specifies the three routes this view reads:

| Route | Answer |
| --- | --- |
| `GET /api/deliveries` | `{deliveries, digest}`; each element is the line of `mnemo delivery status --json` (`workflow`, `linear`, `current`, `model`, `done`, `total`, `prs`, `blockers`) plus `approvals` (`id`, `label`, `gates`, `given: {by, at} \| null`) |
| `GET /api/deliveries/<issue>` | `{workflow, current, blockers, steps, approvals (+ reached), events (last 20, newest first), digest}`; `404` unknown |
| `POST /api/deliveries/<issue>/approvals/<approval>` | body `{"by"}`, `X-CSRF-Token`; `200` the board; `400`, `403`, `404` (names the declared approvals), `409` (who and when) |

Values read from the real CLI on 2026-12-01: `model` is `human` for a human step (`SOL-2062` at
`s10`), and each `prs` entry carries its state (`solario-io/solario-artefact-store#98 OPEN`).

## Goals / Non-Goals

**Goals:**

- Every delivery of the selected space on the Mnemo page, with its stage, in one list.
- The board of one delivery, as `mnemo delivery status <issue>` prints it, plus its approvals and
  last events.
- A pending approval given from the board, with the console's rules and answer.

**Non-Goals:**

- The console routes (`console-delivery`).
- Any other delivery write: recording a step, a backfill, a problem, a gate, a memo.
- A delivery across spaces; the canvas; reaching Linear or GitHub from the browser.
- Removing the delivery entries of the attention list.

## Decisions

### 1. A second list of the list column, not a new column or a third entry

The list column gets a Runs / Deliveries switch (`UI.segmented`, as the run filter); the detail
column shows the run graph or the delivery board after the selection. The Runs list is untouched.
Layer: view (`Mnemo.Deliveries`, `RunList`, `App`).

*Alternatives:* a fourth column (rejected: the page already fills a laptop screen with three); a
panel above the runs like Heartbeats (rejected: 20 open deliveries do not fit a panel, and the
detail column is where a board fits); a third bundle entry (rejected: the session, the space and
the poll are the page's, and a second page would duplicate them).

### 2. "Waits for a person" is computed on the page, from served fields only

In the list, a delivery waits for a person when `model` is `human`, or when one of its approvals
has `given` null and `gates` equal to `current` (the delivery stands at the gated step). The list
does not carry `reached` nor the order of the steps, so a delivery already past a gated step with
the approval still missing is not counted as waiting there; its board, which carries `reached`,
shows the pending approval and its Approve control. Both are one pure function, tested.

*Alternatives:* parse the `blockers` text (rejected: free text, worded by the catalogue, would
break on a rewording); ask `console-delivery` for a `waits_for_person` field (kept as an open
question: it is better, but the route is proposed already and this view must not block on it).

### 3. Two reads, polled only while shown

`GET /api/deliveries` is read when Deliveries is selected, when the space changes, after an
approval, and on the page's poll while Deliveries is shown; the board is read on selection and on
the poll while it is shown. Nothing is read while Runs is shown. `console-delivery` decision 4
exports the space once per request and does not cache, so a poll that reads deliveries while
nobody looks at them would cost an export for nothing. The `digest` lets the page skip a redraw.

*Alternatives:* poll both lists always (rejected: an export per poll for an unseen list); no poll
(rejected: a delivery moves while the page is open, by an agent or a terminal).

### 4. The human step shows a command, never a control

The board of a human step shows `mnemo delivery backfill <issue> --through <step> --summary "…"`
as copyable text: the CLI records a human step only through `backfill` (`record` refuses a human
step, read from `mnemo delivery record --help` on 2026-12-01), and only on linked pull-request
evidence. The console offers no route for it, and this view adds none.

*Alternatives:* a Mark merged button (rejected: no route, and the evidence rule belongs to the
CLI); nothing at all (rejected: the person then asks an agent, which must never do it).

### 5. An approval is never optimistic

The Approve control is disabled with an empty name and while the post is sent; the board is
replaced only by the console's `200` answer; a refusal keeps the board and shows the message, with
who gave the approval on `409`. This is the rule of the orchestrator writes (`mnemo-heartbeats-view`
decision 6) and of the decisions view.

*Alternatives:* show it given at once and roll back (rejected: an approval gates a worktree and the
rest of a delivery; showing it before it exists invites the next act on a false state).

### 6. The fixtures are the contract, provisional until `console-delivery` is merged

The decoders are tested against `deliveries.json`, `delivery.json`, `delivery-approve.json`,
`delivery-approve-given.json` and `delivery-approve-unknown.json`. Until `console-delivery` writes
them on `poc-graphos` `main`, they are written here from its spec under
`tests/Mnemo/fixtures/provisional/`, which `studio:ci` already lists; they are replaced by copies
of the emitted files before this change is archived.

*Alternatives:* wait for the routes (rejected: both sides can be built in parallel, as
`mnemo-heartbeats-view` was); hand-written decoders with no fixture (rejected: drift is silent).

## Risks / Trade-offs

- **The contract moves before it is merged** → the fixtures are marked provisional, and task 5.1
  replaces them with the emitted ones; a renamed field fails a decoder test.
- **The "waits for a person" rule disagrees with the CLI** → it is one pure function with a test
  per case, and task 5.3 compares it with `mnemo delivery status` on the real space.
- **An approval from a browser** → the same act as the command, through the console's session,
  CSRF header and use case; the page adds only a typed name, as the inbox does.
- **A large space** → one export per read on the console side; the view reads only while shown.
  Not measured: the time of one `/api/deliveries` read on 32 workflows (task 5.3).

## Migration Plan

Additive. The view is hidden behind the switch and reads nothing until it is selected; a console
without the routes shows "not served". Rollback: revert the change; no stored state.

## Open Questions

- Should `console-delivery` add `reached` to each approval of the list (it computes it for the
  board already), so that a delivery past its gated step with the approval missing also counts as
  waiting in the list? Deferrable: decision 2 works with the fields proposed, and the board shows
  such an approval either way.
