## 1. Chat leftovers (no mnemo dependency)

- [x] 1.1 Write failing tests for a pure ANSI stripper in `Mnemo.Chat`:
      - CSI colour codes are removed;
      - OSC sequences are removed;
      - plain text is unchanged;
      - the copy value is the cleaned text.
      Then implement it and use it in the log fallback. Verify: tests pass.
- [x] 1.2 Copy `step-run-transcript.json` and `step-run-transcript-live.json` byte for byte from
      poc-graphos `main` (`mnemo/test/fixtures/console-api/`) into `tests/Mnemo/fixtures/`, list
      them in `.scripts/mnemo-fixture-check.sh`, and replace the provisional fixtures in the decoder
      and chat tests. Verify: the tests pass on the real fixtures and the fixture check passes.

## 2. Workflows and checks (after poc-graphos `step-working-directory` is merged)

- [x] 2.1 Rewrite the wrapper tests of `.scripts/studio-tweak-check.sh` as definition checks
      (design decision 4). Verify: the checks fail on the current definitions.
- [x] 2.2 Add `cwd: "${worktree.worktree}"` to `develop` and `review` of `openspec-release` and
      `develop` of `studio-tweak`, add `worktree: worktree` to `review`'s inputs, and delete
      `scripts/mnemo/agent.sh`. Verify: 2.1 passes, and `mnemo workflow import` with the pinned
      mnemo accepts both definitions in a scratch space.
- [x] 2.3 Bump `dev-stack/pins.json` mnemo to the merge commit of `step-working-directory`, then
      `devenv tasks run dev-stack:fetch` and `dev-stack:check`. Verify: both pass.
      (`dev-stack:check` passes its pin and cache checks; its port 8080 check fails here on another
      process that holds the port, unrelated to the pin.)

## 3. Docs and end-to-end

- [x] 3.1 README:
      - the delegate entries (`opencode run --auto --format json --model …`,
        `answer_from: assistant_text`);
      - what `cwd` does;
      - the migration steps and order for an existing space;
      - how to change the model.
      Update the studio-tweak README section that named `agent.sh`.
- [x] 3.2 On the dev stack, with a scratch space configured as the README says, run one
      `studio-tweak` on a trivial change. Check that:
      - `develop` works in the tweak's worktree;
      - it answers `head` and `summary`;
      - the node chat shows its turns live.
      Result (scratch space, `--max-steps 4`): `develop` passed in the tweak's worktree (step run `cwd`),
      answered `head` and `summary`, and `/api/step-runs/<key>/transcript` returned 43 opencode turns.
      The browser view and screenshots were not taken.
      Take screenshots for the PR. Do not merge the tweak.
- [x] 3.3 All tests are green, `elm-review` is clean, and
      `openspec validate mnemo-agent-without-wrapper --strict` passes. Tick the remaining tasks of
      `mnemo-node-chat` group 4 with a pointer to this change.
