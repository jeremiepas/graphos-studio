## Why

The delegate steps of the studio's workflows (`proposal`, `develop` and `review` of
`openspec-release`, and `develop` of `studio-tweak`) run `scripts/mnemo/agent.sh`. It is a bash
wrapper whose only real job is to `cd` into the run's worktree, read from
`<git dir>/mnemo/<workflow>.state`, before it `exec`s `opencode run`. On 2026-12-22 the person
asked why they need a bash file for that. The wrapper has three costs:

- The working directory of a step is invisible in the workflow.
- Two runs of the same workflow share one state file, so their agents land in the same worktree.
- Every change to the agent's command line has to be made in a script rather than in the
  configuration.

The live node chat (`mnemo-node-chat`) needs exactly such a change: `opencode run --format json`.

mnemo `step-working-directory` (poc-graphos) lets a step say `cwd: "${worktree.worktree}"`, and
mnemo `delegate-live-transcript` (#106, merged) adds `answer_from: assistant_text` so an agent that
prints JSON events still answers. With both, the wrapper has nothing left to do.

## What Changes

- **The workflows say where the agent works.**
  - `develop` and `review` of `openspec-release` and `develop` of `studio-tweak` get
    `cwd: "${worktree.worktree}"`. `review` gains the `worktree` input it needs.
  - `proposal` keeps running in the checkout (it has no `cwd`).
- **The delegates run opencode directly.** The documented space configuration (README and
  `dev-stack` example) defines `studio-agent` and `studio-tweak-agent` as
  `argv: [opencode, run, --auto, --format, json, --model, <model>]` with
  `answer_from: assistant_text`.
- **`scripts/mnemo/agent.sh` is deleted.** Its checks in `.scripts/studio-tweak-check.sh` are
  replaced by checks of the workflow definitions (every delegate step that works in a worktree has
  `cwd`). The state files stay: `openspec-release.sh` and `studio-tweak.sh` still use them for their
  own steps, and `prepare` still refuses a second tweak.
- **The rest of `mnemo-node-chat` (its task group 4).**
  - Copy the real transcript fixtures from poc-graphos and drop the provisional ones.
  - Bump the dev-stack mnemo pin to a commit with both mnemo changes.
  - Strip terminal colour codes (ANSI escape sequences) from the raw log shown in the chat's
    fallback.
  - Check the live chat in the browser on a real tweak run.
- **Migration for the person's own space** (`~/.config/mnemo/graphos-studio.yaml` and the
  installed `mnemo`), written as steps in the README. They are applied only with the person's go:
  1. install a mnemo built from the pinned commit;
  2. replace the two delegate entries;
  3. `mnemo workflow import` both workflows.

Not in this change: other spaces' delegates (`opencode-deepseek`); a different agent than opencode;
the `proposal` step's directory.

## Capabilities

### New Capabilities

- `mnemo-agent-delegates`: how the studio's delegate steps are run. That covers the agent command
  line, where it works (`cwd` from the run's worktree), how its answer is read, and the fact that
  its events feed the node chat.

### Modified Capabilities

- `studio-tweak`: *A tweak has its own state and agent target* no longer names `agent.sh`. The
  tweak's `develop` step works in the tweak's worktree through `cwd`.

## Impact

- `.mnemo/workflows/openspec-release.yaml`, `.mnemo/workflows/studio-tweak.yaml`,
  `scripts/mnemo/agent.sh` (deleted), `.scripts/studio-tweak-check.sh`, README, `dev-stack/pins.json`,
  `tests/Mnemo/fixtures/` (real transcript fixtures), `.scripts/mnemo-fixture-check.sh`,
  `src/Mnemo/Chat.elm` (ANSI stripping), `tests/Mnemo/`.
- **Depends on** poc-graphos `step-working-directory` being merged. A workflow with `cwd` is refused
  by a mnemo without it, so the pin bump and the workflow change land together.
- **Order for the person's space:**
  1. Let any run in `develop` or `review` (for example `openspec-release-20261201T124917-e8d2`)
     reach a gate before the delegates are switched.
  2. Install the new mnemo.
  3. Change the two delegates.
  4. Import the workflows.
