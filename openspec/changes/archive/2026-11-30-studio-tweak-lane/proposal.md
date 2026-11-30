## Why

A small improvement of the frontend takes as long as a feature, and nothing shows it while it is
being made.

- **One workflow for every size of change.** `.mnemo/workflows/openspec-release.yaml` is the only
  workflow of the repository: 14 steps, four OpenSpec artifacts written before any code, two human
  gates, a `develop` step of up to 7,200 seconds per attempt, a review by an agent of up to 3,600,
  and a version bump, a tag and a GitHub release at every merge. Measured on GitHub on 2026-11-30:
  pull request #6 (`mnemo-runs-tolerant-decode`, one decoder) was opened on 2026-11-28 at 15:28 UTC
  and merged on 2026-11-29 at 08:53, 17 hours later.
- **Small changes already go around it.** #8 (`fix(release)`) and #10 (`chore(mnemo)`) were merged
  as plain pull requests with no OpenSpec change. Nothing says when that is allowed, and nothing
  checks them before the merge except GitHub's CI.
- **No build on save.** `scripts/dev-stack/studio.sh` runs one optimized `elm make` and serves
  `public/`; the Mnemo bundle is built by the task `mnemo:build`. After an edit a person rebuilds by
  hand. `devenv.nix` holds no watcher.
- **Nothing to look at before the merge.** A reviewer reads a diff; the page of a branch is seen
  only after someone builds that branch.
- **Four `openspec-release` runs were in `develop` on 2026-11-30**, three of them for 19 to 29 hours
  with 0 to 2 tasks done of 18 to 21. A wording or layout fix should not wait behind them, and one
  release state per checkout (`.git/mnemo/openspec-release.state`) means it does.

**The hypothesis, not a result:** with a build on save, and a short workflow that takes one sentence
and ends with a look at the page, a small frontend improvement goes from asked to merged in under an
hour, and a person can make several a day without leaving the specified path for larger changes.
Task 7.2 records the times of the first five tweaks against the 17 hours above.

## What Changes

- **A build on save.** `devenv shell -- studio-watch` rebuilds `public/studio.js` and
  `public/mnemo/mnemo.js` when an Elm source changes, without `--optimize`, and prints the compiler
  error when the build fails, leaving the last good bundle in place. `devenv up` is unchanged.
- **A second workflow, `studio-tweak`**, for a small change described in one sentence:
  `mnemo run studio-tweak --param name=<name> --param idea='...'`. Nine steps: the parameters, the
  tools, a worktree on `tweak/<name>`, the development by an agent (1,800 seconds), a pull request,
  the gate, one approval, the squash merge, the cleanup. No OpenSpec artifact, no agent review, no
  release.
- **A rule that says what a tweak is, checked by the gate.** Only files under `src/`, `tests/`,
  `public/` and `README.md`; at most 8 files and 300 changed lines; no fixture of the console API,
  no `elm.json`. A change outside the rule is refused with the reason and the advice to use
  `openspec-release`; nothing is merged.
- **A page to look at before approving.** `scripts/mnemo/studio-tweak.sh preview <name>` builds the
  worktree of a tweak and serves its `public/` on a local port; the approval names that command and
  the pull request.
- **Its own agent target and state.** The tweak has its own state file, so a tweak runs while an
  `openspec-release` run holds the checkout, and `scripts/mnemo/agent.sh` takes the name of the
  state it reads.
- **A release on demand.** Tweaks merge without a version. `mnemo run studio-release` lists the pull
  requests merged since the last tag, waits for one approval, then bumps the version, tags and
  creates the GitHub release with generated notes, as `openspec-release` does at its merge. The next
  `openspec-release` merge releases pending tweaks too.
- No **BREAKING** change. `openspec-release` keeps its steps and its script's commands.

Not in this change: reloading the browser after a build; a review of a tweak by an agent; several
tweaks at once in one checkout; a backlog of tweaks read from GitHub issues; choosing the model of
the agent (it stays what `MNEMO_STUDIO_MODEL` names); a schedule for the release.

## Capabilities

### New Capabilities

- `studio-tweak`: the tweak workflow, the rule that bounds a tweak, its gate, its preview, its
  single approval and merge, and the release of what was merged without a version.

### Modified Capabilities

- `dev-stack`: gains one requirement, the build on save. The requirement *Frontend is built before
  it is served* is unchanged: `devenv up` still builds once, optimized, and refuses to serve on a
  compile error.

## Impact

- **Files**: `devenv.nix` (`pkgs.watchexec`, the script `studio-watch`, one more step of
  `studio:ci`), new `scripts/dev-stack/watch.sh`, new `.mnemo/workflows/studio-tweak.yaml` and
  `.mnemo/workflows/studio-release.yaml`, new `scripts/mnemo/studio-tweak.sh` and
  `scripts/mnemo/lib.sh` (what it shares with `openspec-release.sh`, which sources it and keeps its
  behaviour), `scripts/mnemo/agent.sh` (the state it reads), new `.scripts/studio-tweak-check.sh`,
  one step in `.github/workflows/studio.yml`, `README.md`. No Elm source changes.
- **Outside the repository**: the space configuration `~/.config/mnemo/graphos-studio.yaml` gains
  the delegate target `studio-tweak-agent` (a person's file; task 5.2).
- **Risk**: a merge to `main` with one approval and no agent review. It is bounded by the rule
  (paths and size), the same local CI as a release, GitHub's checks, and the look at the page.
- `poc-graphos`: none. The workflows use steps mnemo already has.

Every fact above was read on 2026-11-30 at `main` `ecdf7b4`.
