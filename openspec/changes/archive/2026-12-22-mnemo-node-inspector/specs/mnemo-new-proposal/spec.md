## REMOVED Requirements

### Requirement: The thread follows the run as it passes

**Reason**: On 2026-12-21 the person tried the run view with the node inspector on a real
`openspec-release` run and asked for the conversation under the graph to be removed for now: it
repeated the board as text and was not usable. The node inspector explains a step instead.

**Migration**: A step's status, attempt, timing and the run's progress are in the node inspector
(`mnemo-node-inspector`). The thread can come back in a later change, redesigned.

### Requirement: The thread shows the brainstorm and the proposal texts

**Reason**: Removed with the thread, at the person's request on 2026-12-21.

**Migration**: The proposal section of the run view (`mnemo-proposal-summary`) still shows the
proposal; the brainstorm and proposal files stay readable in the change folder and on the console's
step-run page.

### Requirement: A question or a gate is shown with an inline answer or approve control

**Reason**: Removed with the thread, at the person's request on 2026-12-21. Nothing on the run view
answers a question or approves a gate until a redesigned control returns (the action rail of
`mnemo-node-view` is the planned place).

**Migration**: Answer or approve from the console's inbox (`/inbox`) or with
`mnemo approve RUN STEP --by NAME` / `mnemo answer`.
