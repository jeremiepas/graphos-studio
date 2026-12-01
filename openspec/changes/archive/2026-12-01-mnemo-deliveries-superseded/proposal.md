## Why

The Mnemo page shows a space's runs, its decisions and its orchestrators, and nothing of its
deliveries. A person who drives an issue through the delivery workflow (the `solario` space) reads
its steps with `mnemo delivery status <issue>` and gives the catalogue's approval with
`mnemo delivery approve <issue> <approval> --by <name>`, in a terminal.

On 2026-12-01 a person looked for the approval `w3` of `SOL-2060` and did not find it: it had been
given at 10:07 and is stored under the step it gates (`wt`); an `approve … lc` was refused because
`lc` is a step, not an approval. The page where the person was looking could show neither.

The console gains the routes in `console-delivery` (`poc-graphos`): the list of deliveries, the board
of one, and the approval of a declared approval with the session's CSRF token.

**The hypothesis, not a result:** a person who sees a delivery's board and its approvals, given or
waiting, approves at the right moment from the page and asks no agent to do it.

## What Changes

- **A Deliveries view in the Mnemo page**, for the selected space: one row per delivery (issue,
  Linear state, current step, done of total, pull requests, blockers) and, per approval the
  catalogue declares, whether it is given and by whom.
- **The board of a delivery**: its steps and gates in order with their state and the current one
  marked, its blockers, its approvals with the step each gates, given (who, when) or waiting, and its
  last events.
- **Approve from the page**: an approval the delivery has reached and that is not given offers an
  Approve control with the person's name; the page posts it and shows what the console answered: the
  new board, or the refusal (already given by whom, not declared, session expired). Nothing is shown
  as approved before the console says so.
- A console that does not serve `/api/deliveries` (`404`) hides the view and says why.

Not in this change: recording a step, problems, gates, the canvas; the API (`console-delivery`).

## Capabilities

### New Capabilities

- `mnemo-deliveries`: the Deliveries view, the board of one delivery, and the approval of a declared
  approval.

### Modified Capabilities

- `mnemo-workbench`: *The page stays usable when the API fails* gains the approval of a delivery
  among the writes the page may send.

## Impact

- `src/Mnemo/` (a `Deliveries` module, `Api.elm`, `Decode.elm`, `State.elm`, the view), `tests/Mnemo/`
  (decoders and the view against the `console-api` fixtures of `console-delivery`, copied byte for
  byte, provisional until it is merged), `README.md`.
- Depends on `console-delivery` in `poc-graphos` for the routes and fixtures.
