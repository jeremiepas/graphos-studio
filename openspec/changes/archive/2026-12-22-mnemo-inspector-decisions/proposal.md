## Why

The run's conversation was taken off the run view (`mnemo-node-inspector`), and with it the inline
approve and answer controls: a person who sees a gate waiting on the graph has to leave for the
console inbox or the CLI to approve it. The person asked directly for an approve option in the web
view. The node inspector is where a node is explained, so it is where its decision belongs.

## What Changes

- **A "Decision" section in the node inspector**, right under its header and before Status, shown
  only when the open node's step run has a pending decision in the run's inbox:
  - an approval gate shows what is approved (the summary the old approval view showed), the name
    field and an Approve button;
  - a question shows the answer form drawn from its answer schema, the name field and a
    "Send the answer" button.
- **Same write rules as before**: one write per decision, the session's CSRF token through the
  existing `Mnemo.Api`, a "sending" state until the console answers, then recorded (`200`),
  the decision that won (`409`), the console's message with the typed answer kept (`422`), or the
  session-expired message (`401`). After a `200` the page re-reads the run, its graph, the inbox
  and the open step run.
- A node with no pending decision shows no section.
- No new route, no new message: `Approve`, `Answer`, `SetAnswer`, `GotApprove`, `GotAnswer` and the
  thread's write states already exist in `Mnemo.State` and `Mnemo.Thread`.

## Capabilities

### New Capabilities

- `mnemo-inspector-decisions`: approving a gate and answering a question from the node inspector.

### Modified Capabilities

None. `mnemo-node-inspector` is not archived yet, so this is a separate capability rather than a
delta on it.

## Impact

- `src/Mnemo/Inspector.elm`: the Decision section (view code restored from `GraphView.elm` before
  commit bac21a1).
- `src/Mnemo/State.elm`: re-read the run after a `200` write.
- `tests/Mnemo/InspectorTest.elm`: the restored decision tests, opening the node first.
