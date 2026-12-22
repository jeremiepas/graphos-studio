## 1. Pure chat model (no mnemo dependency)

- [x] 1.1 Write failing tests for `Mnemo.Chat`:
      - `merge` appends only new turns and ignores repeated indexes;
      - `merge` sets `next` and `live`;
      - `group` puts a `tool_result` into the card of its `tool_call` by id, even when it arrives in
        a later page;
      - `group` joins consecutive `output` turns;
      - `group` keeps an orphan result as its own item.
      Verify: they fail.
- [x] 1.2 Write a hand-made decoder fixture that follows the route's shape from the
      `delegate-live-transcript` spec, then the turn decoder (`Decode.transcript`): every kind,
      unknown fields ignored, an unknown kind decoded as a generic text turn. Verify: tests pass.
- [x] 1.3 Implement `merge` and `group`. Verify: 1.1 passes.

## 2. State and polling

- [x] 2.1 Write failing tests in `State`:
      - `OpenStepRun` requests `after=0`;
      - a live answer turns the 2 s subscription on, and `live: false` turns it off;
      - `CloseInspector`, `CloseRun` and opening another node stop it and drop late answers;
      - a failed read shows a notice with a retry and stops polling.
      Verify: they fail.
- [x] 2.2 Implement `Api.getStepRunTranscript`, the chat state and the subscription gate.
      Verify: 2.1 passes, and the inspector tests stay green.

## 3. View

- [x] 3.1 Write failing app tests:
      - the finished-agent scenario;
      - markup shown as text;
      - the `live` badge;
      - the "N new turns" control when not at the end;
      - the `source: none` fallback to the log with its note;
      - a human gate saying it has no agent.
      Verify: they fail.
- [x] 3.2 Implement `Chat.view` in the section under the graph:
      - message bubbles;
      - "Thinking" folded;
      - tool cards with pretty-printed JSON arguments and the folded result, errors marked;
      - step markers;
      - output blocks;
      - copy actions;
      - styles in `Tokens.elm`.
      Add scroll pinning with `Browser.Dom`. Verify: 3.1 passes and `elm-review` is clean.

## 4. Agent, fixtures and pin (after poc-graphos `delegate-live-transcript` is merged)

- [x] 4.1 Copy `step-run-transcript.json` and `step-run-transcript-live.json` byte for byte from
      poc-graphos into `tests/Mnemo/fixtures/`, list them in `.scripts/mnemo-fixture-check.sh`, and
      replace the hand-made fixture of 1.2. Verify: the decoder tests pass on them and the script
      passes.
- [x] 4.2 `scripts/mnemo/agent.sh`: `opencode run --format json`. In the example configuration and
      the README: `answer_from: assistant_text` for `studio-agent` and `studio-tweak-agent`. Bump
      `dev-stack/pins.json` mnemo to the merge commit. Verify: `devenv tasks run dev-stack:check`
      passes, and a `studio-tweak` run on the dev stack passes its develop step with an answer read.
      Done by `mnemo-agent-without-wrapper` (no wrapper: `--format json` and `answer_from` are in the
      README's delegate entries, the pin is bumped, 4.1 landed in its group 1; checked in a scratch space).
- [ ] 4.3 Browser check on the dev stack, with screenshots for the PR (live run pending: the log fallback was checked, the live-run screenshot is still to take):
      - follow a running delegate node live;
      - scroll up and see the "new turns" control;
      - let it finish;
      - open an old node and see the log fallback;
      - close.
- [x] 4.4 Update the README Mnemo section (done 2026-12-22, "Node inspector, Decision and node chat"). All tests are green and
      `openspec validate mnemo-node-chat --strict` passes.
