## Why

On 2026-12-21 the person removed the run's conversation from the run view (it repeated the board as
text) and asked for something else in its place: **the chat of the selected node**. When they click
a node that passed, runs or waits, the page should show the agent's messages and its tool calls,
and add them **as the agent loops**. Today the node inspector (`mnemo-node-inspector`, PR #58)
shows a step run's status and the run's progress, and points to the console's step page for the
rest. mnemo is getting what is needed: `step-run-trace-route` (poc-graphos #105) and
`delegate-live-transcript`, which adds `GET /api/step-runs/<step-run>/transcript?after=<n>`. That
route serves normalized turns, live while a delegate runs.

**Hypothesis, not a result:** watching the turns arrive is enough to tell a stuck agent from a
working one without a terminal. Nothing here is measured.

## What Changes

- **A node chat under the graph.** Where the conversation was, a section shows the chat of the
  node opened in the inspector. It has a header (step, status, `live` badge while running, number of
  turns) and the turns in order:
  - user and assistant messages as text bubbles;
  - reasoning folded under "Thinking";
  - each tool call as a card (name, arguments pretty-printed when they are JSON) with its result
    folded underneath (error results marked);
  - step markers with tokens and cost;
  - raw output lines grouped in one monospace block;
  - a truncation note.
  All text is rendered as text, never as HTML or Markdown.
- **Live while the node runs.** While the transcript answers `live: true`, the page asks again
  every 2 s with `after=next` and appends only the new turns. The chat stays pinned to the bottom
  unless the person scrolled up, in which case a "N new turns ↓" button appears. Polling stops when
  the step run is no longer live, when another node is opened, or when the inspector or the run is
  closed. A late answer for another node is dropped.
- **Passed and waiting nodes too.** A finished node shows its whole transcript once. A node with no
  transcript shows the route's reason. For a step run from before transcripts existed, the chat
  falls back to the step-run log (stdout and stderr) and says so.
- **The studio agent prints events.** `scripts/mnemo/agent.sh` runs `opencode run --format json`,
  and the `graphos-studio` space configuration example gives the delegates
  `answer_from: assistant_text`, so the step's answer is still read. The README says both are needed
  for a structured chat.
- **Fixtures from mnemo.** `step-run-transcript.json` and `step-run-transcript-live.json` are copied
  byte for byte from `poc-graphos` and checked by `.scripts/mnemo-fixture-check.sh`. The dev-stack
  mnemo pin moves to the merge commit of `delegate-live-transcript`.

Not in this change: answering a question or approving a gate from the chat (the action rail of
`mnemo-node-view`); server push; editing or re-sending a message.

## Capabilities

### New Capabilities

- `mnemo-node-chat`: the chat of the selected node, covering its turns and how each kind is shown,
  live polling with `after`, scroll pinning, the stop conditions, the fallback to the log, and the
  unavailable states.

### Modified Capabilities

None in `openspec/specs/`. This change takes the trace of a step run that the unarchived
`mnemo-node-inspector` planned for the inspector (moved out of that change on 2026-12-21).

## Impact

- **Code**:
  - a new `src/Mnemo/Chat.elm` (view and pure merge of pages of turns);
  - `src/Mnemo/State.elm` (chat state, poll subscription, stop rules);
  - `src/Mnemo/Api.elm` (`getStepRunTranscript`) and `src/Mnemo/Decode.elm` (turns);
  - `src/Mnemo/GraphView.elm` (the chat section where the thread was);
  - `src/Studio/DesignSystem/Tokens.elm`;
  - `scripts/mnemo/agent.sh`;
  - the space configuration example and the README;
  - `tests/Mnemo/**`, `tests/Mnemo/fixtures/` and `dev-stack/pins.json`.
- **Depends on** `poc-graphos` `delegate-live-transcript` (and #105) being merged for the fixtures
  and the pin. The view and the pure merge can be written first against the spec's shape.
- **Base**: built on `mnemo-node-inspector` (PR #58).
- **Security**: turns hold prompts, file contents and command outputs. They are rendered as text
  nodes only, and links are not made clickable.
- **Load**: one request every 2 s per open, running node, and none otherwise.
