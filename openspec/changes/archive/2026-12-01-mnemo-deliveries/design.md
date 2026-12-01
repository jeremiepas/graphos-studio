## Context

The Mnemo page is an Elm entry (`src/Mnemo/Main.elm`) split into `State`, `RunList`, `GraphView`,
`Parts`; reads are polled, writes use the session's CSRF token (`Api.elm`), and every decoder is
tested against `console-api` fixtures copied from `poc-graphos`. `console-delivery` adds three
routes and their fixtures.

## Goals / Non-Goals

**Goals:** see the deliveries and the board of one; approve a reached, waiting approval.
**Non-Goals:** record a step, change a gate, the canvas.

## Decisions

### 1. A view module beside the others

`Mnemo.Deliveries` holds the list and the board; `State` holds its model and messages. The list is
read with the other reads of the poll; the board on selection and after an approval.
*Rejected: a tab inside the run view.* A delivery is not a run.

### 2. The page shows what the console answered

An approval is pending until the answer: `200` replaces the board with the one it carries; a refusal
shows its message. *Rejected: optimistic display.* The rule of every write of the page.

### 3. Provisional fixtures until `console-delivery` merges

The fixtures are copied from the backend branch into `tests/Mnemo/fixtures/provisional/` and moved
once the change is on `poc-graphos` main, as earlier changes did.

## Risks / Trade-offs

- **An approval from a browser** → same rule as the command; the name is typed; the console refuses
  a second one.

## Open Questions

None.
