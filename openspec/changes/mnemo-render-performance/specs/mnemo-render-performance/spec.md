## ADDED Requirements

### Requirement: Pointer moves without a drag do not update the page

The Mnemo page SHALL NOT send a message to `update` for a `mousemove` over the run graph when no drag is
in progress. While a drag is in progress, the page SHALL apply at most one pan per animation frame,
summing the moves received since the previous frame. Drag, wheel zoom, keyboard pan and Fit SHALL behave
as `mnemo-workbench` specifies.

#### Scenario: Hovering the graph

- **WHEN** the pointer moves across the run graph with no button pressed
- **THEN** no `DragTo` (or equivalent) message reaches `update`, and `view` is not called

#### Scenario: Dragging the graph

- **WHEN** the person drags the graph and the browser fires 5 `mousemove` events within one animation
  frame
- **THEN** the viewport moves by the sum of the 5 deltas and the page renders once for that frame

### Requirement: The run graph layout is computed once per graph

The page SHALL compute the layout of the selected run's graph, and the position index derived from it,
when the graph is stored or replaced by a different graph. The page SHALL reuse that layout for every
render, viewport change, selection change, theme change and poll that leaves the graph equal. The Debug
view SHALL cache its subgraph layout the same way. `view` functions MUST NOT call `Layout.layout`.

#### Scenario: Panning reuses the layout

- **WHEN** the person pans or zooms a graph of 150 nodes
- **THEN** `Layout.layout` is not called

#### Scenario: A poll returns the same graph

- **WHEN** the poll's `GET /api/runs/<key>` answer decodes to a graph equal to the stored one
- **THEN** the stored graph and its layout are kept unchanged

#### Scenario: The graph changes

- **WHEN** the poll answer adds a step to the graph
- **THEN** the layout is recomputed once and the new node is drawn

### Requirement: Unchanged poll answers keep the stored value

For each polled resource (runs, workflows, inbox, orchestrator, orchestrators, approvals, backlog,
deliveries, the selected run and its proposal), the page SHALL compare the decoded answer with the stored
value. When the two are equal, the page SHALL keep the stored value, so that a lazily rendered section
that reads it is skipped. A changed answer SHALL replace the stored value as before. Error handling and
notices SHALL be unchanged.

#### Scenario: Idle page

- **WHEN** a full poll cycle returns answers equal to the stored values
- **THEN** every lazy section of the page is skipped and no DOM node changes

#### Scenario: A run changes status

- **WHEN** one run of `/api/runs` goes from `running` to `succeeded`
- **THEN** the run list shows the new status within one poll period

### Requirement: Static and heavy sections render lazily

The page SHALL render the design-system stylesheet lazily, keyed on the theme alone. It SHALL render each
of these sections lazily, keyed on the fields it reads:

- the run list;
- the graph SVG (edges and nodes);
- the inspector;
- the configuration, backlog, deliveries and approvals pages;
- the chat drawer.

A section MUST NOT take the whole model as a lazy argument.

#### Scenario: Typing in the chat

- **WHEN** the person types in the space chat drawer
- **THEN** the stylesheet, the run list and the graph SVG are not rebuilt

### Requirement: The run list draws a bounded window

The run list SHALL draw at most 100 runs of the current filter, then a "Show more" control. Each press of
the control SHALL add 100 more. The filter counts and the group headings SHALL count every run, not only
the ones drawn. A selected run outside the window SHALL still be drawn.

#### Scenario: Many runs

- **WHEN** the space has 500 runs and no filter is set
- **THEN** 100 run rows are drawn, the counts say 500, and "Show more" is shown

#### Scenario: Selected run deep in the list

- **WHEN** the selected run is the 300th of the filter
- **THEN** its row is drawn and marked selected

### Requirement: A render budget check runs in CI

The repository SHALL include a render-budget check that loads the Mnemo page with a fixture of 500 runs
and a 150-node graph. CI SHALL run it with the other checks, and it SHALL fail when either of these
happens:

- a `mousemove` without a drag reaches `update`;
- an idle poll cycle (all answers equal) changes the DOM.

#### Scenario: Regression caught

- **WHEN** a change makes `view` call `Layout.layout` again or drops the equality check of a poll answer
- **THEN** the render-budget check fails in CI, naming the case
