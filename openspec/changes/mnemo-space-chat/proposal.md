## Why

To know what happens in a space (what runs, why a run failed, what waits for a person, what a step
cost) a person reads several Mnemo pages and the CLI. jeremiepas/graphos-studio#54 asks for a chat panel
per space, with a model picker, that answers from the live state of mnemo and links to what it used.

The backend is merged: poc-graphos #125 (`console-chat`) serves `GET /api/chat/models` and
`POST /api/chat` (Server-Sent Events) over a closed list of read-only tools. This change is the studio
side of it.

## What Changes

- **A Chat drawer on every Mnemo page**, opened by a Chat button in the header and scoped to the
  selected space. It lists the models of the console (default from the answer, context size, a "no tools"
  badge), keeps the conversation of each space in memory, and takes a question in a text box.
- **The answer is read as it arrives.** Elm's Http cannot read a body while it arrives, so the page uses
  the ports it already has: a small `public/mnemo/chat-stream.js` posts the request with `fetch()`
  (same-origin cookie, `X-CSRF-Token`), cuts the event stream into frames and sends each to Elm through a
  port. Elm decodes the events. The script has no `eval` and no `innerHTML`, and a node test suite checks it
  against the console's own fixture.
- **What the drawer shows:** each tool call as a collapsed line (name, ok or failed, size, arguments inside);
  the answer as plain text, never markup; the objects it cites as links (a run or step run opens in the Runs
  view of the page, a pull request in a new tab with `rel="noopener noreferrer"`); a usage line with the
  model, tokens, calls and cost; and an `error` event inline, with the text already received kept.
- **A proposed action is a button, never an action.** `retry` opens the run, its step and the retry form
  with the note typed; `approve` opens To approve; `start` opens the Backlog; `resume`, `cancel` and
  `answer` open the run. The person confirms in the existing form with their name. The chat sends no write.
- **A console without a model endpoint** (`404` on `GET /api/chat/models`) shows "This console has no
  model endpoint." and no input.
- **Fixtures from mnemo.** `chat-models.json` and `chat-stream.txt` are copied byte for byte from poc-graphos
  into `tests/Mnemo/fixtures/console-chat/` and checked by `.scripts/fixture-drift-check.sh`.

Not in this change: a conversation kept across page loads; the model's tokens streamed one by one (the
console sends the answer as one `delta` today, and the page already appends every `delta`); Markdown in
answers; a write by the model.

## Capabilities

### New Capabilities

- `mnemo-space-chat`: the chat drawer, the stream reader, citations, proposed actions and their limits.

### Modified Capabilities

None.

## Impact

- New: `src/Mnemo/SpaceChat.elm` (state, update, view), `src/Mnemo/SpaceChatData.elm` (decoders and the
  request body), `public/mnemo/chat-stream.js`, `tests/Mnemo/SpaceChatTest.elm`,
  `tests/viewer/chat-stream.test.mjs`, the `console-chat` fixtures.
- Changed: `Mnemo.Api` (three ports and `getChatModels`), `Mnemo.State` (the chat model, the pending open of
  a run), `Mnemo.App` (header button, drawer), the Tokens stylesheet, `boot.js`, `index.html`, and the scripts
  `mnemo-entry-check.sh`, `viewer-check.sh`, `package-bundles.sh`, `fixture-drift-check.sh`.
- No new Elm package. No credential: the page only sends the session cookie and CSRF token it already has.
