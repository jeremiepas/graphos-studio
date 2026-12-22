## Why

Three requests about the Mnemo page:

- **#22.** A delivery's pull requests are plain text in its row and are missing from its board. To
  open an open pull request, a person has to copy its number and find it on GitHub.
- **#23.** The Approve control of a delivery's approval only names the gated step, and a gate in the
  run thread only shows its question. Neither says what the person is approving.
- **#24.** The Spaces panel lists only the spaces the console serves. Nothing shows the other spaces
  the memory graph holds.

The console side is in poc-graphos #70 (`console-delivery-links-spaces`). It serves
`pull_requests` with a URL, the summary data on the board, and `GET /api/spaces`.

## What Changes

- **Pull request links.** The delivery row and the board link each pull request to the `url` the
  console serves, in a new tab with `rel="noopener noreferrer"`, followed by its state. A pull
  request without a URL stays text, and the page never builds a URL. "none" stays. The row becomes
  a group: a select button, then links that keyboard users can reach, because a link inside a
  button is not reachable.
- **Approval summary.** The Approve control of a delivery is always drawn after a read-only summary.
  The summary covers:
  - the delivery, the approval id and label, the gated step with its title and state
  - the current step and the done-of-total count, and the blockers
  - the pull requests as links, and the OpenSpec changes
  - the recent events of the gate, newest first: three shown, the rest under "more"

  Anything the console did not give says "not available". In the run thread, an approval gate draws
  the same kind of summary before its Approve button. It covers the run, the step run, the gated
  step's state, what the gate asks, the run's position and blockers, the recent step runs, and the
  loaded proposal's change. Pull requests and step titles are not available there.
- **Every space.** The Spaces panel reads `GET /api/spaces` with the session and lists the served
  spaces, which stay selectable and show their counts. Under "Not served by this console" it lists
  the other spaces with their counts and the console's `console.spaces` hint, and offers no control.
  A console without the route (`404`) leaves the panel as before. A failed read says the list is
  not available and keeps the served spaces.

## Capabilities

### New Capabilities

### Modified Capabilities

- `mnemo-deliveries-view`: pull request links in the row and on the board, and the summary before
  an approval.
- `mnemo-workbench`: the run thread's approval summary, and every space in the Spaces panel.

## Impact

- `src/Mnemo/Decode.elm`: `PullRequest`, `SpaceList`, and the new board and event fields, decoded
  as optional so the pinned console still decodes.
- `src/Mnemo/Summary.elm` and `src/Mnemo/Spaces.elm` are new.
- `src/Mnemo/RunList.elm`, `src/Mnemo/GraphView.elm`, `src/Mnemo/App.elm`, `src/Mnemo/State.elm`
  and `src/Mnemo/Api.elm` change.
- Provisional fixtures are copied from poc-graphos #70. They become merged copies once it merges
  and the pin moves.
