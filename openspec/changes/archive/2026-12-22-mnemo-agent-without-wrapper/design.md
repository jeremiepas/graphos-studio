## Context

`scripts/mnemo/agent.sh` reads `<git dir>/mnemo/<openspec-release|studio-tweak>.state`, `cd`s into
the recorded worktree, and `exec`s `opencode run --auto --model …`. The space configuration points
`studio-agent` and `studio-tweak-agent` at it. mnemo now offers:
- `cwd` on a step (`step-working-directory`, poc-graphos, to merge first);
- `answer_from: assistant_text` and live transcripts (`delegate-live-transcript`, #106, merged
  `2e80df9`).

The node chat (`mnemo-node-chat`, merged with #58) still has its task group 4 open: real fixtures,
the agent's `--format json`, the pin, and the browser check. Read on graphos-studio `main`
`233b2c9`, 2026-12-22.

## Goals / Non-Goals

**Goals:** no wrapper; the directory in the workflow; the live chat working end to end; a migration
the person can follow for their own space.

**Non-Goals:** changing other spaces; changing the scripts of command steps; making the model
configurable per run.

## Decisions

**1. `cwd: "${worktree.worktree}"` on the three delegate steps.** The `worktree` step already
answers `worktree`. `review` gets `inputs.worktree: worktree` so the name is in its scope, the same
way `develop` has it. Alternative: keep the wrapper and only add `--format json`. Rejected because
the person asked to drop the bash file, and the shared state file is a real concurrency bug.

**2. The model in the configuration.** `MNEMO_STUDIO_MODEL` was an override read by the wrapper.
Without the wrapper, the model is written in the delegate's `argv` in the space configuration, as
the other spaces already do. The README says how to change it.

**3. State files stay.** `openspec-release.sh` and `studio-tweak.sh` read and write them for their
own command steps (`prepare` refuses a second tweak, the `worktree` step records the path). Only the
agent stops reading them.

**4. Checks replace the wrapper's tests.** `.scripts/studio-tweak-check.sh` tested the wrapper's
three modes. It now checks the definitions instead:
- every delegate step that depends on `worktree` has `cwd: "${worktree.worktree}"`;
- `agent.sh` is absent;
- the README's delegate snippet holds `--format json` and `answer_from: assistant_text`.

**5. ANSI stripping in `Chat.elm`, pure.** A small function removes `ESC [ … final-byte` sequences
(CSI) and `ESC ]…BEL` (OSC) from log text before it is rendered and copied. Alternative: strip in
mnemo. Rejected because the log is the program's raw output and other readers may want it as is.

**6. The person's space is migrated by hand, with the README.** The change does not edit
`~/.config/mnemo/graphos-studio.yaml` or the installed binary. The README gives the exact steps
(install, two delegate entries, import) and the order with runs in progress.

## Risks / Trade-offs

- [A run in `develop` when the delegates switch would read its answer the new way] → the migration
  order says to switch only when no run is in a delegate step.
- [An older mnemo refuses `cwd` at import] → the pin bump and the workflow change ship in the same
  PR. The README says the workflows need mnemo ≥ the pinned commit.
- [opencode's JSON events change] → mnemo's normalizer falls back to `output` turns, and the answer
  path needs only the assistant text.

## Migration Plan

1. Merge poc-graphos `step-working-directory`.
2. Merge this change (pin, workflows, wrapper removed).
3. For the person's space, once no run is in a delegate step: install mnemo from the pin, update the
   two delegates, and re-import `openspec-release` and `studio-tweak`.

## Open Questions

None.
