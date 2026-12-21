## Context

After PR #58, the run view shows the graph, its legend and, when a node is open, the inspector
(Status, Progress, Output, and a trace summary with the console link). The conversation under the
graph was removed on 2026-12-21. `State` holds `stepRunKey`, `stepRun` and `stepRunNotice`. The run
is polled with `poll_seconds` from the session. mnemo's `delegate-live-transcript` serves
`/transcript?after=n` with `{key, status, live, source, turns, next, truncated, unavailable}`.

## Goals / Non-Goals

**Goals:** a readable chat of one step run, live while it runs, with bounded network use and no
lost or duplicated turns.

**Non-Goals:** actions from the chat, server push, several open chats, and search inside a chat.

## Decisions

**1. Pure page merge in `Mnemo.Chat`.** `merge : Page -> Chat -> Chat` appends the turns whose index
is at least the chat's `next`, ignores the ones it already has (a retried request can answer them
twice), and sets `next` and `live`. Grouping (`tool_result` into its call by id, runs of `output`
into one block) is a pure `group : List Turn -> List Item`, recomputed on view. Alternative: mutate
groups in place. Rejected because grouping on view is simpler to test, and turns are ≤ a few
thousand.

**2. Poll with `Time.every 2000` while live, gated in `subscriptions`.** The subscription exists only
while `chat.live && not chat.loading && chat.key == stepRunKey`, so closing anything stops it by
construction. Requests in flight carry the key, and an answer for another key is dropped.
Alternative: chain the next request on each answer with `Process.sleep`. Rejected because it is
harder to stop cleanly on close.

**3. Scroll pinning through ports-free DOM tasks.** After a merge, when the chat was at its end
(measured before the update with `Browser.Dom.getViewportOf "mnemo-chat"`), the page sets the
viewport to the end. Otherwise it counts the unseen turns for the "N new turns" control. This uses
no port and no JS. Alternative: CSS `overflow-anchor`. Rejected because it does not pin to the end
in every browser.

**4. Where the chat lives.** A full-width section under the graph and its legend, in the place of
the removed thread, with a max height of `70vh` and its own scroll. The inspector keeps the status
on the right. Alternative: inside the inspector. Rejected because 520 px is too narrow for tool
outputs, and the person asked for it "in place of" the conversation.

**5. Fallback to the log.** For `source: none`, the step run detail the inspector already read holds
`log`, so no extra request is needed.

**6. Wrapper and answer.** `agent.sh` adds `--format json`. Without mnemo's
`answer_from: assistant_text`, the answer would be read from the last event and the step would fail.
So the wrapper change ships with the configuration example and README, and the pin bump makes the
dev stack's mnemo understand it. The person's own `~/.config/mnemo/graphos-studio.yaml` is not edited
by the change: the README gives the two lines.

## Risks / Trade-offs

- [A long run accumulates thousands of turns in the DOM] → tool results are folded (`<details>`), so
  their bodies are not laid out until opened. If it is still slow, a later change virtualizes.
- [The wrapper ships before the person's config has `answer_from`] → the release steps would fail to
  read their answer. The README and the PR say to add it first. Task 4.2 checks it on the dev stack
  before merge.
- [2 s polls re-read the transcript on the server] → one node at a time, only while live.

## Migration Plan

1. Merge poc-graphos `delegate-live-transcript`.
2. Bump the pin.
3. Add `answer_from: assistant_text` to the `studio-agent` and `studio-tweak-agent` delegates in the
   space configuration.
4. Merge this change.

## Open Questions

None blocking.
