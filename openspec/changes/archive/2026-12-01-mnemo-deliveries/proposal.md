## Why

The Mnemo page of the Studio shows the runs of a space. Most of the work a person follows in the
`solario` space is not runs but delivery workflows, and the page shows nothing of them.

- **Measured on 2026-12-01, space `solario`:** `GET /api/runs` answers one run
  (`discovery-run-eval-20261125T102434-d601`), while `mnemo delivery status --json` lists 32
  delivery workflows, 20 of them not done (8 at the human merge `s10`, the others between `s0` and
  `s9`). The person opened the Studio, saw one run and asked where `SOL-2062` was.
- **A delivery shows only when it waits for a person.** The console's attention list carries a
  delivery as a text entry (8 of them that day); a delivery that is moving, such as `SOL-2062` at
  step `wt` that morning, is on no page at all. Its steps, its gates and its approvals are read
  only with `mnemo delivery status <issue>` in a terminal.
- **An approval is a terminal command.** The catalogue's approval `w3` gates the worktree step of
  every delivery; giving it is `mnemo delivery approve <issue> w3 --by <name>`, never from the page.
- **The routes are proposed, not served.** `console-delivery` in `poc-graphos` (proposed
  2026-12-01, branch `console-delivery-s1`, not merged) specifies `GET /api/deliveries`,
  `GET /api/deliveries/<issue>` and `POST /api/deliveries/<issue>/approvals/<approval>`, and names
  this change as the Studio view that reads them.

**The hypothesis, not a result:** a person who sees every delivery of the space, its current step,
its pull requests and its approvals on the page where the runs are, follows the deliveries and
gives an approval at the right moment without a terminal. How long a delivery waits at `w3` today
is not measured; task 1.1 records a baseline before any code.

## What Changes

- **A Deliveries view in the Mnemo page.** For the selected space, one row per delivery workflow:
  the issue, its Linear state, its current step, who does that step (a person or an agent's
  model), the steps done over the total, its pull requests, its blocker count, and its approvals
  given or pending. A filter separates the deliveries that wait for a person, the ones that move,
  and the ones done. The header counts the deliveries that wait for a person.
- **The board of one delivery.** Selecting a row shows every step and gate in board order with its
  state and title, the current one marked, the blockers of the current step, each approval with
  the step it gates, who gave it and when or that it is pending, and the last delivery events.
  A human step shows the command that records it, never a control.
- **Give a pending approval from the board.** A pending approval that the delivery has reached
  offers Approve with the typed name, posted to
  `POST /api/deliveries/<issue>/approvals/<approval>` with the session's `X-CSRF-Token`. The page
  shows the board the console answers, or its refusal (`409` with who gave it, `404` naming the
  declared approvals), never an approval as given before the console said so.
- **The runs and the deliveries are two lists of one page.** The runs view is unchanged; the page
  switches between Runs and Deliveries, and the choice stays while the page is open.
- The view keeps the page's rules: the design system, the keyboard, a text for every state, and
  the last data kept when a read fails; a console that does not serve the routes (`404`) says
  "not served".

Not in this change: the console routes (`console-delivery`, in `poc-graphos`); recording a step,
raising or resolving a problem, changing a gate (the board shows the command, as the console
route offers no such write); the delivery canvas; Linear or GitHub reached from the browser (the
page shows what the console answers); who a person is (the name is typed, as everywhere on the
page).

## Capabilities

### New Capabilities

- `mnemo-deliveries-view`: the Deliveries view of the Mnemo page: the list of the space's delivery
  workflows with their stage, the board of one delivery, and the approval of a declared approval.

### Modified Capabilities

- `mnemo-workbench`: the requirement *The page stays usable when the API fails* lists the writes
  the page may make; it now also lists the approval of a delivery approval.

## Impact

- **Code**: `src/Mnemo/**` (a `Deliveries` module for the list, the board and the approval;
  `Api.elm`, `Decode.elm`, `State.elm` and `App.elm` gain the two reads, the write and the
  Runs/Deliveries switch), `tests/Mnemo/**` (fixtures and tests), `README.md`. No new Elm
  dependency is expected; task 2.1 confirms it.
- **Depends on `console-delivery`** in `poc-graphos` for the three routes and their fixtures
  (`deliveries.json`, `delivery.json`, `delivery-approve.json`, `delivery-approve-given.json`,
  `delivery-approve-unknown.json`). The view is built against copies of those fixtures; its live
  check waits for that change to be merged and released.
- **Security.** The approval is the first delivery write from the Studio. It uses the console's own
  origin, session cookie and write header, sends no credential, and needs a typed name; the rule
  that an agent never approves stays with the console, which an agent has no session for.
- No new store, port or origin. The graph Studio is not changed.
