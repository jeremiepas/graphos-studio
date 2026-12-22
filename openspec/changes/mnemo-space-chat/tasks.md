## 1. Fixtures and decoders

- [x] 1.1 Copy `chat-models.json` and `chat-stream.txt` from poc-graphos `console-chat` (#125) byte for byte
      into `tests/Mnemo/fixtures/console-chat/`, embed them in `tests/Mnemo/Fixtures.elm` and check both in
      `.scripts/fixture-drift-check.sh`.
- [x] 1.2 Write failing tests for the model list and each event decoder against those files (optional fields
      missing or null, an unknown event, a broken payload), then `Mnemo.SpaceChatData`. Verify: they pass.

## 2. The stream reader

- [x] 2.1 Write `tests/viewer/chat-stream.test.mjs` (frames from the console's fixture, chunk boundaries, CRLF,
      the request's method, credentials and CSRF header, refusal, failure, abort, no eval or innerHTML).
- [x] 2.2 Write `public/mnemo/chat-stream.js`, the three ports in `Mnemo.Api`, and the glue in `boot.js`.
      Extend `mnemo-entry-check.sh`, `viewer-check.sh` and `package-bundles.sh` for the new file.

## 3. State and view

- [x] 3.1 Write failing tests for the request (body, caps, finished answers only), a turn built from the stream
      (done, error, interrupted, refused, lost connection, another turn ignored, stop, new conversation) and the
      models per space. Then `Mnemo.SpaceChat` (state and update).
- [x] 3.2 Write failing view tests (picker, no-tools badge, plain text, collapsed tool line, citation links,
      a proposal that only emits `OpenProposal`, inline error, Send enabled by a draft), then the view.
- [x] 3.3 Route citations and proposals in `Mnemo.State` through a pending open of the run, its step and the
      note; add the Chat button and the drawer to `Mnemo.App`, and the `spacechat-*` rules to the Tokens
      stylesheet.

## 4. Verify

- [x] 4.1 `elm-test`, `elm-review`, `elm-format --validate --elm-version=0.19 src tests`, both `elm make --optimize`
      targets, `.scripts/mnemo-entry-check.sh`, `.scripts/fixture-drift-check.sh`,
      `.scripts/check-workflow-pinning.sh`, `.scripts/viewer-check.sh`.
- [x] 4.2 `openspec validate mnemo-space-chat --strict`.
- [ ] 4.3 Person: open the drawer against a console with `console.chat` configured and ask a question with a
      real model (the tests call none).
