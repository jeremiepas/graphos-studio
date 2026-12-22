## Context

The console streams the answer of `POST /api/chat` as Server-Sent Events (poc-graphos `console-chat`). The
Mnemo page is an Elm program with a few ports (`saveTheme`, `copyString`) glued in `public/mnemo/boot.js`.

## Decisions

1. **A port and a small script, not a whole-body Http read.** Elm's Http gives the body only when the
   request ends. The console sends `tool_call` and `tool_result` events as they happen, and a model that
   runs for a while is otherwise a blank wait. Ports already exist, so `chat-stream.js` (about 150 lines)
   posts with `fetch()` and a body reader, and hands Elm one message per frame. Rejected: reading the whole
   body in Http (no live tool lines; a dropped connection loses what was already received).
2. **The script cuts frames, Elm decodes them.** The script does the one thing Elm cannot (reading a
   stream): it normalises line ends, splits on blank lines and sends `{turn, kind: "frame", event, data}` with
   `data` still JSON text. Refusals before a stream (`400`, `403`, `404`), a broken connection and the end of
   the body are the other three messages. Decoding stays in Elm, with the other decoders, and is tested
   against the fixture.
3. **One turn, one number.** Each request has a turn number; the page ignores a message of another turn,
   so a stopped request or a late frame changes nothing. `Stop` aborts the request through a port.
4. **The conversation is memory only, per space.** A space switch reads the models of the new space and
   keeps the other conversation. Only finished answers go back to the console as `assistant` messages, so it
   never receives half a reply; the newest 40 messages are sent, each cut to 20000 characters, which are the
   limits of `Domain/Chat.hs`.
5. **A proposal opens an existing form.** The page keeps a `pendingOpen` (run, step, note). It selects the run,
   and once the run's detail is on the page it opens the step and types the note in the retry form. Nothing in
   the chat module sends a write, and it does not import `Mnemo.State`; the two messages that leave it
   (`OpenCitation`, `OpenProposal`) are handled by the page.
6. **Links.** A run or step run is a button that routes inside the page (a step run key is read as its run
   and step). A pull request is an `<a>` with `target="_blank" rel="noopener noreferrer"`, and only an
   `http(s)` address becomes a link.
7. **Plain text.** The answer, tool arguments and errors are text nodes in a `white-space: pre-wrap` block.

## Risks

- The console sends the answer as one `delta` today: the drawer shows a "Thinking" line and the tool calls
  until it lands. When tokens stream, the page already appends each `delta`.
- A page opened without the session cookie (the one-time URL not used) gets `401`/`403`: the drawer says so
  and the person reopens the URL.
